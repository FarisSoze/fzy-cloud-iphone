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

/// The backup card on Home: how the last backup went, the two latest copies and "انسخ الآن". The headline opens the
/// backup screen, which has the rest (the schedule, the backup drive).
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

            Panel(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    Button {
                        model.homeSheet = .backup
                    } label: {
                        headline(backup: backup, health: health)
                    }
                    .buttonStyle(PressScale())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHint("يفتح تفاصيل النسخ الاحتياطي")

                    if let backup {
                        // Lead of the "backup started" moment: the bar comes in as the button leaves, together.
                        if running {
                            RunningProgress(phase: backup.phase)
                                .transition(
                                    reduceMotion
                                        ? AnyTransition.opacity
                                        : AnyTransition.opacity.combined(with: .offset(y: -6))
                                )
                        }

                        if health == .late && !running {
                            Text(BackupWords.lateHint)
                                .font(.footnote)
                                .foregroundStyle(Palette.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if let failure = backup.failureText, !running {
                            Notice(failure, tone: .bad)
                        }

                        Hairline()

                        VStack(alignment: .leading, spacing: 10) {
                            // While one runs, or after a failed or missed one, these are not the backup in the headline.
                            if health == .running || health == .failed || health == .late {
                                Text("آخر نسخة مكتملة")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Palette.inkMuted)
                            }
                            CopyRow(symbol: "Icon/CloudFiles", title: "ملفات السحابة", snapshot: backup.lastFiles)
                            CopyRow(symbol: "Icon/Databases", title: "قواعد البيانات", snapshot: backup.lastDocker)
                        }
                    }

                    // While a backup runs, the headline and the bar show it, so the button steps aside.
                    if !running {
                        BackupStartControl(confirm: $confirmStart)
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
        .backupStartDialog(isPresented: $confirmStart)
        .sensoryFeedback(.success, trigger: model.backupStartCount)
        .sensoryFeedback(trigger: model.backupMessage) { _, new in
            new == nil ? nil : SensoryFeedback.warning
        }
    }

    // MARK: Parts

    /// The backup tile icon wearing the state as a badge, the headline with the next run under it, and the arrow
    /// to the backup screen.
    @ViewBuilder
    private func headline(backup: BackupState?, health: BackupHealth) -> some View {
        let loading = backup == nil && model.status == nil && model.statusError == nil
        let text: String = backup != nil
            ? health.headline
            : (loading ? "يجيب حالة النسخ…" : "ما وصلت بيانات النسخ من الكمبيوتر")
        let shownHealth: BackupHealth = backup != nil ? health : .unknown
        // Only under a healthy headline: anything else already has its own line below.
        let next: String? = shownHealth == .ok ? BackupWords.nextLine(backup?.next) : nil

        HStack(alignment: .center, spacing: 14) {
            if typeSize.isAccessibilitySize {
                // No room for the icon: the state's shape sits before the words instead.
                HealthBadge(health: shownHealth, loading: loading, size: 26)
            } else {
                TileIcon(name: "Tile/Backup", size: 48)
                    .overlay(alignment: .bottomTrailing) {
                        HealthBadge(health: shownHealth, loading: loading, size: 22)
                            .offset(x: 6, y: 6)
                    }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                if let next {
                    Text(next)
                        .font(.footnote)
                        .foregroundStyle(Palette.inkMuted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            FzyGlyph("Icon/Forward", size: 13, relativeTo: .footnote)
                .foregroundStyle(Palette.inkMuted)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

// MARK: - Shared with the backup screen

/// Words both the card and the backup screen say.
enum BackupWords {
    static let lateHint = "ما صارت نسخة من أكثر من يوم ونص. خلّ الكمبيوتر شغّال وقت النسخة الليلية، أو اضغط «انسخ الآن»."

    /// The next nightly run, only while it is still ahead: a time that has already passed would look live.
    static func nextText(_ next: Date?) -> String {
        guard let next, next > Date() else { return "—" }
        return Fmt.relative(next)
    }

    /// "النسخة الجاية بكرة 4:30 ص", or nothing when there is no run ahead.
    static func nextLine(_ next: Date?) -> String? {
        guard let next, next > Date() else { return nil }
        return "النسخة الجاية \(Fmt.relative(next))"
    }

    /// A moment with its time of day, for the rows under the backup clock: "اليوم 4:41 ص", "بكرة 4:30 ص", and on any
    /// other day the date with the time ("5 Dec 4:30 ص"), since the clock marks a time of day.
    static func whenText(_ date: Date, now: Date = Date()) -> String {
        let cal = Fmt.calendar
        let near = [-1, 0, 1].contains { offset in
            cal.date(byAdding: .day, value: offset, to: now).map { cal.isDate(date, inSameDayAs: $0) } ?? false
        }
        return near ? Fmt.relative(date, now: now) : "\(Fmt.shortDate(date, now: now)) \(Fmt.time(date))"
    }

    static func attachedText(_ attached: Bool?) -> String {
        switch attached {
        case .some(true): return "موصّل"
        case .some(false): return "مو موصّل"
        case .none: return "—"
        }
    }
}

/// A small round badge in the state's colour with its shape inside (a spinner while loading).
struct HealthBadge: View {
    private let health: BackupHealth
    private let loading: Bool
    private let size: CGFloat

    init(health: BackupHealth, loading: Bool = false, size: CGFloat) {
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

/// One of the two latest copies as a plain row: what, when (the prominent part), how big, and files it could not
/// copy. On one line (the name wraps if the line gets tight); the name over the rest at accessibility sizes.
/// Never cut off.
struct CopyRow: View {
    private let symbol: String
    private let title: String
    private let snapshot: BackupSnapshot?
    @ScaledMetric(relativeTo: .subheadline) private var sizeColumn: CGFloat = 64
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
        VStack(alignment: .leading, spacing: 4) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    name
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        time
                        size
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    name
                    Spacer(minLength: 8)
                    time
                        .layoutPriority(1)
                    // One width for both rows, so the two times line up.
                    size
                        .frame(minWidth: sizeColumn, alignment: .trailing)
                        .layoutPriority(1)
                }
            }
            if let errors = snapshot?.errors, errors > 0 {
                Text(verbatim: "ملفات لم تُنسخ: \(errors)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.inkWarn)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Label {
            Text(title)
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            FzyGlyph(symbol, size: 15, relativeTo: .subheadline)
                .foregroundStyle(Palette.inkMuted)
        }
        .font(.subheadline)
    }

    private var time: some View {
        Text(timeText)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(Color.primary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var size: some View {
        Text(Fmt.bytes(snapshot?.size))
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Palette.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.numericText())
    }
}

/// What the running backup is doing, over a thin bar that keeps sweeping. The PC sends no percentage, so the bar
/// only says "working": it never pretends to know how far along the backup is.
struct RunningProgress: View {
    private let phase: String?

    init(phase: String?) {
        self.phase = phase
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Fmt.backupPhase(phase))
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            SweepBar()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Indeterminate progress. Constant motion, so linear. With Reduce Motion the bar stays put and only breathes.
struct SweepBar: View {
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

/// "انسخ الآن", with the reason under it when it can't be used. It only asks: the dialog that starts the backup
/// hangs on the screen around it (`backupStartDialog`), so a poll that removes this button can't close the dialog.
struct BackupStartControl: View {
    @Environment(AppModel.self) private var model
    @Binding private var confirm: Bool

    init(confirm: Binding<Bool>) {
        _confirm = confirm
    }

    var body: some View {
        let reason = blockedReason

        VStack(spacing: 10) {
            Button {
                model.clearBackupMessage()
                confirm = true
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
            .disabled(model.backupStarting || !model.isLive || model.status?.backup?.attached == false)
            .accessibilityHint(reason ?? "")

            if let reason {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(Palette.inkMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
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
}

private struct BackupStartDialog: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding private var isPresented: Bool

    init(isPresented: Binding<Bool>) {
        _isPresented = isPresented
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "تنسخ ملفات السحابة الحين؟",
                isPresented: $isPresented,
                titleVisibility: .visible
            ) {
                Button("ابدأ النسخ") {
                    Task { await model.startBackup() }
                }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text("بينسخ ملفات السحابة (الصور والأوراق) على قرص النسخ E. ممكن ياخذ وقت، والسحابة تكمل شغلها عادي. كلمات السر وتطبيق «الملفات» ما تدخل في هذي النسخة، تنتسخ مع النسخة الليلية بس.")
            }
    }
}

extension View {
    /// The "تنسخ ملفات السحابة الحين؟" dialog for a screen that holds a `BackupStartControl`.
    func backupStartDialog(isPresented: Binding<Bool>) -> some View {
        modifier(BackupStartDialog(isPresented: isPresented))
    }
}
