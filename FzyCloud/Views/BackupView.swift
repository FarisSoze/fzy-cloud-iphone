import SwiftUI
import UIKit

/// The backup page, pushed from the night panel on Home: the state under the moon, "انسخ الآن", then the last two
/// backups and the schedule.
struct BackupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmStart = false

    init() {}

    var body: some View {
        let _ = model.today // relative times ("اليوم" / "أمس") roll over at midnight
        let backup = model.status?.backup
        // Running only while the PC answers: a status from before it stopped answering is not "running now".
        let running = model.isBackupRunning
        let health = backup?.health(running: running) ?? .unknown

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // While the PC is not answering this is the last state it sent: said in words.
                if backup != nil && !model.isLive {
                    StaleNote("هذي آخر حالة وصلت من الكمبيوتر، \(Fmt.relative(model.lastUpdated))")
                        .padding(.bottom, 16)
                }

                MoonPanel(backup: backup, health: health, running: running, loading: model.status == nil && model.statusError == nil)

                // While a backup runs, the panel shows the progress, so the button steps aside.
                if !running {
                    VStack(spacing: 12) {
                        startButton(attached: backup?.attached)
                        if let reason = blockedReason {
                            Text(reason)
                                .font(.footnote)
                                .foregroundStyle(Theme.inkSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.top, 20)
                    .transition(.opacity)
                }

                if let message = model.backupMessage {
                    NoticeView(text: message, tone: .warning)
                        .padding(.top, 12)
                        .transition(.opacity)
                }

                if let backup {
                    if let failure = backup.failureText, !running {
                        NoticeView(text: failure, tone: .bad)
                            .padding(.top, 20)
                    }

                    if health == .late && !running {
                        Text("ما صارت نسخة من أكثر من يوم ونص. خلّ الكمبيوتر شغّال وقت النسخة الليلية، أو اضغط «انسخ الآن».")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 20)
                    }

                    // While one runs, or after a failed or missed one, these are not the backup in the headline.
                    SectionLabel(health == .running || health == .failed || health == .late ? "آخر نسخة مكتملة" : "آخر نسخة")
                        .padding(.top, 32)
                    VStack(alignment: .leading, spacing: 16) {
                        SnapshotRow(symbol: "Icon/CloudFiles", title: "ملفات السحابة", snapshot: backup.lastFiles)
                        Hairline()
                        SnapshotRow(symbol: "Icon/Databases", title: "قواعد البيانات", snapshot: backup.lastDocker)
                    }
                    .surface()
                    .padding(.top, 12)

                    SectionLabel("الجدول")
                        .padding(.top, 32)
                    VStack(alignment: .leading, spacing: 16) {
                        PlainRow(title: "النسخة الجاية", value: nextText(backup.next))
                        Hairline()
                        PlainRow(
                            title: "قرص النسخ (E)",
                            value: attachedText(backup.attached),
                            valueColor: backup.attached == false ? Theme.warnText : Theme.inkSecondary
                        )
                    }
                    .surface()
                    .padding(.top, 12)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .animation(Motion.adaptive(reduceMotion), value: running)
            .animation(Motion.adaptive(reduceMotion), value: model.backupMessage)
        }
        .background(Theme.page)
        .refreshable { await model.refresh() }
        .navigationTitle("النسخ الاحتياطي")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Theme.page, for: .navigationBar)
        // On the page, not on the button: a poll that starts a backup removes the button but must not close the dialog.
        .confirmationDialog(
            "تنسخ ملفات السحابة الحين؟",
            isPresented: $confirmStart,
            titleVisibility: .visible
        ) {
            Button("ابدأ النسخ") {
                Task { await model.startBackup() }
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("بينسخ ملفات السحابة (الصور والأوراق) على قرص النسخ E. ممكن ياخذ وقت، والسحابة تكمل شغلها عادي. كلمات السر وتطبيق «الملفات» ما تدخل في هذي النسخة، تنتسخ مع النسخة الليلية بس.")
        }
        .sensoryFeedback(.success, trigger: model.backupStartCount)
        .sensoryFeedback(trigger: model.backupMessage) { _, new in
            new == nil ? nil : SensoryFeedback.warning
        }
    }

    /// Why "انسخ الآن" can't be used right now: said under the button, and as its VoiceOver hint.
    private var blockedReason: String? {
        if let error = model.statusError {
            switch error {
            case .offline:
                return "الجوال مو متصل بالإنترنت، تقدر تنسخ أول ما يرجع."
            case .unreachable:
                return "الكمبيوتر ما يرد الحين، تقدر تنسخ أول ما يرجع."
            default:
                return "ما قدرت أوصل للكمبيوتر الحين، جرّب بعد شوي."
            }
        }
        if model.status?.backup?.attached == false {
            return "وصّل قرص النسخ E بالكمبيوتر عشان تقدر تنسخ."
        }
        return nil
    }

    /// The next nightly run, only while it is still ahead: a time that has already passed would look live.
    private func nextText(_ next: Date?) -> String {
        guard let next, next > Date() else { return "—" }
        return Fmt.relative(next)
    }

    private func attachedText(_ attached: Bool?) -> String {
        switch attached {
        case .some(true): return "موصول"
        case .some(false): return "مو موصول"
        case .none: return "—"
        }
    }

    private func startButton(attached: Bool?) -> some View {
        Button {
            model.clearBackupMessage()
            confirmStart = true
        } label: {
            HStack(spacing: 8) {
                if model.backupStarting {
                    ProgressView()
                } else {
                    FzyGlyph("Icon/BackupNow")
                        .accessibilityHidden(true)
                }
                Text("انسخ الآن")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        // Not while the PC isn't answering or without drive E: the PC would only refuse. The line under it says why.
        .disabled(model.backupStarting || !model.isLive || attached == false)
        .accessibilityHint(blockedReason ?? "")
    }
}

/// The page's one bright element: the moon (the nightly backup), with the state's mark and words beside it.
private struct MoonPanel: View {
    let backup: BackupState?
    let health: BackupHealth
    let running: Bool
    /// The first status hasn't arrived yet.
    let loading: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var moonSize: CGFloat = 40

    init(backup: BackupState?, health: BackupHealth, running: Bool, loading: Bool) {
        self.backup = backup
        self.health = health
        self.running = running
        self.loading = loading
    }

    private var headline: String {
        if backup != nil { return health.headline }
        if loading { return "يجيب حالة النسخ…" }
        return "ما وصلت بيانات النسخ من الكمبيوتر"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ZStack {
                Circle()
                    .fill(Night.moon.opacity(0.08))
                    .frame(width: moonSize * 2.4, height: moonSize * 2.4)
                Circle()
                    .fill(Night.moon.opacity(0.06))
                    .frame(width: moonSize * 1.7, height: moonSize * 1.7)
                FzyGlyph.sized("Icon/NightPending", at: moonSize)
                    .foregroundStyle(Night.moon)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Group {
                        if running || (backup == nil && loading) {
                            ProgressView()
                        } else if backup != nil {
                            FzyGlyph(health.symbol, size: 20, relativeTo: .title3)
                                .foregroundStyle(health.color)
                                .id(health.symbol)
                                .transition(.opacity)
                        } else {
                            FzyGlyph("Icon/Unknown", size: 20, relativeTo: .title3)
                                .foregroundStyle(Theme.neutral)
                        }
                    }
                    .font(.title3)
                    .accessibilityHidden(true)

                    Text(headline)
                        .font(.title2.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }
                if running {
                    Text(Fmt.backupPhase(backup?.phase))
                        .font(.body)
                        .foregroundStyle(Theme.inkSecondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let at = backup?.lastFiles?.at {
                    Text("ملفات السحابة \(Fmt.relative(at))")
                        .font(.body)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .nightSurface(padding: 24)
    }
}

/// One backup: what it covers, when it ran (the prominent line), its size and any files it could not copy.
private struct SnapshotRow: View {
    let symbol: String
    let title: String
    let snapshot: BackupSnapshot?
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var typeSize

    init(symbol: String, title: String, snapshot: BackupSnapshot?) {
        self.symbol = symbol
        self.title = title
        self.snapshot = snapshot
    }

    private var timeText: String {
        snapshot?.at == nil ? "ما فيه نسخة للحين" : Fmt.relative(snapshot?.at)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if !typeSize.isAccessibilitySize {
                FzyGlyph(symbol, size: 15, relativeTo: .subheadline)
                    .foregroundStyle(Theme.inkMuted)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                Text(timeText)
                    .font(.body.weight(.medium).monospacedDigit())
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if typeSize.isAccessibilitySize {
                    sizeText
                    errorsText
                }
            }
            if !typeSize.isAccessibilitySize {
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 4) {
                    sizeText
                    errorsText
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var sizeText: some View {
        Text(Fmt.bytes(snapshot?.size))
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Theme.inkSecondary)
            .contentTransition(.numericText())
    }

    /// Files this backup could not copy, if any.
    @ViewBuilder
    private var errorsText: some View {
        if let errors = snapshot?.errors, errors > 0 {
            Text(verbatim: "ملفات ما انتسخت: \(errors)")
                .font(.footnote)
                .foregroundStyle(Theme.warnText)
        }
    }
}

/// A name and its value on the far side; the value moves under the name at accessibility text sizes.
struct PlainRow: View {
    let title: String
    let value: String
    let valueColor: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, value: String, valueColor: Color = Theme.inkSecondary) {
        self.title = title
        self.value = value
        self.valueColor = valueColor
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        layout {
            Text(title)
                .font(.body)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !typeSize.isAccessibilitySize {
                Spacer(minLength: 8)
            }
            Text(value)
                .font(.body.monospacedDigit())
                .foregroundStyle(valueColor)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // One VoiceOver stop: the name, then the value.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}
