import AppIntents
import Foundation

// Siri and Shortcuts. Each intent talks to the PC with the paired token from the Keychain (nothing new is stored).
// Intents that change something need the phone to be unlocked (`requiresAuthentication`).

// MARK: - Mode

enum ModeChoice: String, AppEnum {
    case normal, gaming, local

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "وضع الكمبيوتر"
    static let caseDisplayRepresentations: [ModeChoice: DisplayRepresentation] = [
        .normal: "العادي",
        .gaming: "الألعاب",
        .local: "محلي فقط"
    ]

    var mode: PCMode {
        switch self {
        case .normal: return .normal
        case .gaming: return .gaming
        case .local: return .local
        }
    }
}

struct SetModeIntent: AppIntent {
    static let title: LocalizedStringResource = "غيّر وضع الكمبيوتر"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "الوضع")
    var mode: ModeChoice

    init() {}

    init(mode: ModeChoice) {
        self.mode = mode
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let client = try IntentSupport.client()
        let target = mode.mode
        let result: SwitchResult
        do {
            result = try await client.setMode(target)
        } catch {
            throw IntentSupport.failure(error)
        }
        if !result.ok && result.mode == nil {
            throw IntentFailure(result.message ?? "ما تغيّر الوضع. جرّب مرة ثانية.")
        }
        let applied = PCMode(raw: result.mode) ?? target
        await IntentSupport.refreshApp()
        let text = result.message.flatMap { $0.isEmpty ? nil : $0 } ?? "تم. \(applied.sentence)."
        return .result(dialog: "\(text)")
    }
}

// MARK: - Status

struct CloudStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "وش حالة السحابة"

    init() {}

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let client = try IntentSupport.client()
        let status: CloudStatus
        do {
            status = try await client.status()
        } catch {
            let mapped = APIClient.map(error)
            if mapped.isUnreachable {
                let text = mapped == .offline ? "الجوال مو متصل بالإنترنت." : "الكمبيوتر ما يرد الحين."
                return .result(value: text, dialog: "\(text)")
            }
            throw IntentSupport.failure(error)
        }
        let text = IntentSupport.summary(of: status)
        return .result(value: text, dialog: "\(text)")
    }
}

// MARK: - Backup

struct BackupNowIntent: AppIntent {
    static let title: LocalizedStringResource = "انسخ الآن"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let client = try IntentSupport.client()
        let result: (started: Bool, message: String?)
        do {
            result = try await client.startBackup()
        } catch {
            throw IntentSupport.failure(error)
        }
        guard result.started else {
            throw IntentFailure(result.message ?? "ما قدرت أبدأ النسخ الحين.")
        }
        Prefs.manualBackupAt = Date()
        await IntentSupport.refreshApp()
        return .result(dialog: "بدأ النسخ. تشوف تقدّمه في التطبيق.")
    }
}

// MARK: - Photo processing

struct PausePhotosIntent: AppIntent {
    static let title: LocalizedStringResource = "أوقف معالجة الصور"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await IntentSupport.setPhotosPaused(true)
        return .result(dialog: "وقفت معالجة الصور. الصور تنرفع عادي، وتجهيزها ينتظر لين ترجّعها.")
    }
}

struct ResumePhotosIntent: AppIntent {
    static let title: LocalizedStringResource = "شغّل معالجة الصور"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await IntentSupport.setPhotosPaused(false)
        return .result(dialog: "رجعت معالجة الصور تشتغل.")
    }
}

// MARK: - Phrases

struct FzyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SetModeIntent(),
            phrases: [
                "شغّل وضع \(\.$mode) في \(.applicationName)",
                "رجّع الوضع \(\.$mode) في \(.applicationName)",
                "وضع \(\.$mode) في \(.applicationName)",
                "غيّر وضع الكمبيوتر في \(.applicationName)"
            ],
            shortTitle: "وضع الكمبيوتر",
            systemImageName: "desktopcomputer"
        )
        AppShortcut(
            intent: CloudStatusIntent(),
            phrases: [
                "وش حالة السحابة في \(.applicationName)",
                "\(.applicationName) وش حالة السحابة",
                "حالة السحابة في \(.applicationName)"
            ],
            shortTitle: "حالة السحابة",
            systemImageName: "icloud"
        )
        AppShortcut(
            intent: BackupNowIntent(),
            phrases: [
                "انسخ الآن في \(.applicationName)",
                "\(.applicationName) انسخ الآن"
            ],
            shortTitle: "انسخ الآن",
            systemImageName: "externaldrive.badge.timemachine"
        )
        AppShortcut(
            intent: PausePhotosIntent(),
            phrases: [
                "أوقف معالجة الصور في \(.applicationName)",
                "\(.applicationName) أوقف معالجة الصور"
            ],
            shortTitle: "أوقف معالجة الصور",
            systemImageName: "pause.circle"
        )
        AppShortcut(
            intent: ResumePhotosIntent(),
            phrases: [
                "شغّل معالجة الصور في \(.applicationName)",
                "\(.applicationName) شغّل معالجة الصور"
            ],
            shortTitle: "شغّل معالجة الصور",
            systemImageName: "play.circle"
        )
    }
}

// MARK: - Support

/// An error Siri says out loud.
struct IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var localizedStringResource: LocalizedStringResource {
        "\(text)"
    }
}

enum IntentSupport {
    /// The paired PC, or a clear "pair first".
    static func client() throws -> APIClient {
        guard let server = Prefs.server, let token = Keychain.readToken() else {
            throw IntentFailure("الجوال مو مربوط بالكمبيوتر. افتح التطبيق واربطه أول.")
        }
        return APIClient(baseURL: server, token: token)
    }

    static func failure(_ error: Error) -> IntentFailure {
        let mapped = APIClient.map(error)
        if case .unauthorized = mapped {
            return IntentFailure("انفصل هذا الجوال عن الكمبيوتر. افتح التطبيق واربطه من جديد.")
        }
        return IntentFailure(mapped.message.isEmpty ? "ما قدرت أوصل للكمبيوتر." : mapped.message)
    }

    static func setPhotosPaused(_ paused: Bool) async throws {
        let client = try client()
        let result: SwitchResult
        do {
            result = try await client.setPhotosPaused(paused)
        } catch {
            throw failure(error)
        }
        if !result.ok && result.paused == nil {
            throw IntentFailure(result.message ?? "ما قدرت أغيّر معالجة الصور. جرّب مرة ثانية.")
        }
        await refreshApp()
    }

    /// If the app is open, its screens catch up right away (and the widget with them).
    static func refreshApp() async {
        await MainActor.run {
            let model = AppEnvironment.model
            guard model.isPaired, !model.isDemo else { return }
            Task { await model.refresh(events: false) }
        }
    }

    /// One spoken paragraph: the PC's own summary, the last backup and the mode.
    static func summary(of status: CloudStatus) -> String {
        var parts: [String] = []
        if status.cloudOff {
            parts.append("السحابة طافية بطلبك.")
        } else {
            let summary = status.summary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !summary.isEmpty {
                parts.append(summary.hasSuffix(".") ? summary : summary + ".")
            } else if status.healthy == true {
                parts.append("كل شيء شغّال.")
            } else {
                parts.append("فيه شي يحتاج نظرة.")
            }
        }
        if let backup = status.backup {
            if backup.running {
                parts.append("النسخ شغّال الحين.")
            } else if let failure = backup.failureText {
                parts.append("فشلت آخر نسخة: \(failure)")
            } else if let at = backup.lastFiles?.at {
                parts.append("آخر نسخة \(Fmt.relative(at)).")
            }
        }
        if let mode = PCMode(raw: status.mode) {
            parts.append("\(mode.sentence).")
        }
        if status.photosPaused == true {
            parts.append("ومعالجة الصور موقفة.")
        }
        if status.updates > 0 {
            parts.append(Fmt.counted(status.updates, one: "فيه تحديث جاهز لتطبيق واحد.", two: "فيه تحديث جاهز لتطبيقين.", few: "تطبيقات عليها تحديث.", many: "تطبيق عليه تحديث."))
        }
        // Spoken text: no direction marks.
        return parts.joined(separator: " ")
            .replacingOccurrences(of: "\u{2066}", with: "")
            .replacingOccurrences(of: "\u{2069}", with: "")
    }
}
