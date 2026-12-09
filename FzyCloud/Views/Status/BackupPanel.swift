import SwiftUI
import UIKit

extension BackupHealth {
    /// The card's headline: the answer to "did last night's backup run?". Also announced by `AppModel`.
    var headline: String {
        switch self {
        case .ok: return "آخر نسخة سليمة"
        case .late: return "فاتت النسخة الليلية"
        case .failed: return "فشلت آخر نسخة"
        case .running: return "النسخ شغّال الحين"
        case .unknown: return "ما فيه نسخة للحين"
        }
    }

    var fill: Color {
        switch self {
        case .ok: return Palette.good
        case .late: return Palette.warn
        case .failed: return Palette.bad
        case .running: return Color.accentColor
        case .unknown: return Palette.idle
        }
    }

    /// The state's shape, so it reads without colour too.
    var glyph: String {
        switch self {
        case .ok: return "Icon/BackupFinished"
        case .late: return "Icon/Attention"
        case .failed: return "Icon/Cross"
        case .running: return "Icon/BackupRunning"
        case .unknown: return "Icon/Dash"
        }
    }
}

/// The backup band on Home: how the last backup went, the two latest copies, the next run, drive E, and "انسخ الآن".
struct BackupPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var confirmStart = false

    init() {}

    var body: some View {
        let _ = model.today // relative times ("اليوم" / "أمس") roll over at midnight
        let backup = model.status?.backup
        // Running only while the PC answers: a status from before it stopped answering is not "running now".
        let running = model.isBackupRunning
        let health = backup?.health(running: running) ?? .unknown
        let staleNote: String? = backup != nil && !model.isLive
            ? "هذي آخر حالة وصلت من الكمبيوتر، \(Fmt.relative(model.lastUpdated))"
            : nil

        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("النسخ الاحتياطي", note: staleNote)

            Panel {
                VStack(alignment: .leading, spacing: 18) {
                    headline(backup: backup, health: health)

                    if let backup {
                        // Lead of the "backup started" moment: the strip comes in as the button leaves, together.
                        if running {
                            RunningStrip(phase: backup.phase)
                                .transition(
                                    reduceMotion
                                        ? AnyTransition.opacity
                                        : AnyTransition.opacity.combined(with: .offset(y: -6))
                                )
                        }

                        if health == .late && !running {
                            Text("ما صارت نسخة من أكثر من يوم ونص. خلّ الكمبيوتر شغّال وقت النسخة الليلية، أو اضغط «انسخ الآن».")
                                .font(.footnote)
                                .foregroundStyle(Palette.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        snapshots(backup, health: health)

                        if let failure = backup.failureText, !running {
                            Notice(failure, tone: .bad)
                        }

                        Hairline()

                        facts(backup)
                    }

                    // While a backup runs, the headline and the strip show the progress, so the button steps aside.
                    if !running {
                        VStack(spacing: 10) {
                            startButton(attached: backup?.attached)
                            if let reason = blockedReason {
                                Text(reason)
                                    .font(.footnote)
                                    .foregroundStyle(Palette.inkMuted)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .transition(.opacity)
                    }

                    if let message = model.backupMessage {
                        Notice(message, tone: .warning)
                            .transition(.opacity)
                    }
                }
            }
        }
        .animation(Motion.choose(Motion.out(0.32), reduceMotion: reduceMotion), value: running)
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: model.backupMessage)
        // On the panel, not on the button: a poll that starts a backup removes the button but must not close the dialog.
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

    // MARK: Parts

    /// The backup tile icon wearing the state as a badge, and the headline.
    @ViewBuilder
    private func headline(backup: BackupState?, health: BackupHealth) -> some View {
        let loading = backup == nil && model.status == nil && model.statusError == nil
        let text: String = backup != nil
            ? health.headline
            : (loading ? "يجيب حالة النسخ…" : "ما وصلت بيانات النسخ من الكمبيوتر")
        let shownHealth: BackupHealth = backup != nil ? health : .unknown

        HStack(alignment: .center, spacing: 14) {
            if typeSize.isAccessibilitySize {
                // No room for the icon: the state's shape sits before the words instead.
                HealthBadge(health: shownHealth, loading: loading, size: 26)
            } else {
                TileIcon(name: "Tile/Backup", size: 54)
                    .overlay(alignment: .bottomTrailing) {
                        HealthBadge(health: shownHealth, loading: loading, size: 24)
                            .offset(x: 6, y: 6)
                    }
            }
            Text(text)
                .font(.title3.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func snapshots(_ backup: BackupState, health: BackupHealth) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))

        VStack(alignment: .leading, spacing: 10) {
            // While one runs, or after a failed or missed one, these are not the backup in the headline.
            if health == .running || health == .failed || health == .late {
                Text("آخر نسخة مكتملة")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.inkMuted)
            }
            layout {
                SnapshotWell(symbol: "Icon/CloudFiles", title: "ملفات السحابة", snapshot: backup.lastFiles)
                SnapshotWell(symbol: "Icon/Databases", title: "قواعد البيانات", snapshot: backup.lastDocker)
            }
        }
    }

    @ViewBuilder
    private func facts(_ backup: BackupState) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))

        layout {
            Fact(symbol: "Icon/BackupScheduled", title: "النسخة الجاية", value: nextText(backup.next))
            Fact(
                symbol: backup.attached == false ? "Icon/DriveMissing" : "Icon/BackupDrive",
                title: "قرص النسخ (E)",
                value: attachedText(backup.attached),
                valueInk: backup.attached == false ? Palette.inkWarn : Color.primary
            )
        }
    }

    private func startButton(attached: Bool?) -> some View {
        Button {
            model.clearBackupMessage()
            confirmStart = true
        } label: {
            HStack(spacing: 10) {
                if model.backupStarting {
                    ProgressView()
                } else {
                    FzyGlyph("Icon/BackupNow", size: 17, relativeTo: .headline)
                        .accessibilityHidden(true)
                }
                Text("انسخ الآن")
            }
        }
        .buttonStyle(ProminentCapsule())
        // Not while the PC isn't answering or without drive E: the PC would only refuse. The line under it says why.
        .disabled(model.backupStarting || !model.isLive || attached == false)
        .accessibilityHint(blockedReason ?? "")
    }

    // MARK: Words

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
}

/// A small round badge in the state's colour with its shape inside (a spinner while loading).
private struct HealthBadge: View {
    private let health: BackupHealth
    private let loading: Bool
    private let size: CGFloat

    init(health: BackupHealth, loading: Bool, size: CGFloat) {
        self.health = health
        self.loading = loading
        self.size = size
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(loading ? Palette.well : health.fill)
            if loading {
                ProgressView()
                    .controlSize(.mini)
            } else {
                FzyGlyph.sized(health.glyph, at: size * 0.46)
                    .foregroundStyle(Color.white)
                    .id(health.glyph)
                    .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .padding(2.5)
        .background(Palette.surface, in: Circle())
        .accessibilityHidden(true)
    }
}

/// One of the two latest copies, in a well: when (the prominent line), how big, and files it could not copy.
private struct SnapshotWell: View {
    private let symbol: String
    private let title: String
    private let snapshot: BackupSnapshot?

    init(symbol: String, title: String, snapshot: BackupSnapshot?) {
        self.symbol = symbol
        self.title = title
        self.snapshot = snapshot
    }

    private var timeText: String {
        snapshot?.at == nil ? "ما فيه نسخة للحين" : Fmt.relative(snapshot?.at)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(title)
            } icon: {
                FzyGlyph(symbol, size: 13, relativeTo: .footnote)
            }
            .font(.footnote)
            .foregroundStyle(Palette.inkMuted)
            Text(timeText)
                .font(.headline.monospacedDigit())
                .fixedSize(horizontal: false, vertical: true)
            Text(Fmt.bytes(snapshot?.size))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Palette.inkMuted)
                .contentTransition(.numericText())
            if let errors = snapshot?.errors, errors > 0 {
                Text(verbatim: "ملفات ما انتسخت: \(errors)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.inkWarn)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.well, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// What the running backup is doing, over a thin bar that sweeps right to left (reading direction).
private struct RunningStrip: View {
    private let phase: String?

    init(phase: String?) {
        self.phase = phase
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Fmt.backupPhase(phase))
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            SweepBar()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Indeterminate progress. Constant motion, so linear. With Reduce Motion the bar stays put and only breathes.
private struct SweepBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {}

    var body: some View {
        TimelineView(.animation) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            GeometryReader { proxy in
                let width = proxy.size.width
                let segment = width * 0.34
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.accentColor.opacity(0.18))
                    if reduceMotion {
                        Capsule()
                            .fill(Color.accentColor.opacity(0.45 + 0.35 * sin(seconds * 2.4)))
                    } else {
                        let progress = seconds.truncatingRemainder(dividingBy: 1.5) / 1.5
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: segment)
                            .offset(x: width - (width + segment) * progress)
                    }
                }
                .clipShape(Capsule())
            }
        }
        .frame(height: 4)
        // Plain left-to-right coordinates, so the sweep's direction is set by the numbers above (right to left).
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
