import SwiftUI
import UIKit

extension BackupHealth {
    var color: Color {
        switch self {
        case .ok: return .statusGreen
        case .late: return .statusAmber
        case .failed: return .statusRed
        case .running: return .accentColor
        case .unknown: return Color(uiColor: .systemGray)
        }
    }

    /// The state's shape, so it reads without colour too (the same shapes as in Events and the banners).
    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .late: return "exclamationmark.triangle.fill"
        case .failed: return "xmark.octagon.fill"
        case .running: return "arrow.triangle.2.circlepath"
        case .unknown: return "minus.circle.fill"
        }
    }

    /// The card's headline: the answer to "did last night's backup run?".
    var headline: String {
        switch self {
        case .ok: return "آخر نسخة سليمة"
        case .late: return "فاتت النسخة الليلية"
        case .failed: return "فشلت آخر نسخة"
        case .running: return "النسخ شغّال الحين"
        case .unknown: return "ما فيه نسخة للحين"
        }
    }
}

/// Last files and database backups, failure reason, next run, drive E, and "انسخ الآن".
struct BackupCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmStart = false

    /// Written out so the view never depends on a synthesized initializer (the SDK 27 `@State` macro may not make one).
    init() {}

    var body: some View {
        let _ = model.today // relative times ("اليوم" / "أمس") roll over at midnight
        let backup = model.status?.backup
        // Running only while the PC answers: a status from before it stopped answering is not "running now".
        let running = model.isBackupRunning
        let health = backup?.health(running: running) ?? .unknown

        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("النسخ الاحتياطي")

            // While the PC is not answering the card shows the last state it sent: said in words, in the same line and
            // place as the storage section below, so nothing on the page reads as live. The values stay as they are.
            if backup != nil && !model.isLive {
                Label("هذي آخر حالة وصلت من الكمبيوتر، \(Fmt.relative(model.lastUpdated))", systemImage: "clock.arrow.circlepath")
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
                    .padding(.horizontal, 4)
            }

            Card(spacing: 16) {
                if backup != nil {
                    BackupHeader(symbol: health.symbol, color: health.color, headline: health.headline)
                } else if model.status == nil && model.statusError == nil {
                    BackupHeader(symbol: nil, color: .secondary, headline: "يجيب حالة النسخ…")
                } else {
                    BackupHeader(
                        symbol: "minus.circle.fill",
                        color: Color(uiColor: .systemGray),
                        headline: "ما وصلت بيانات النسخ من الكمبيوتر"
                    )
                }

                if let backup {
                    if running {
                        RunningBanner(phase: backup.phase)
                            .transition(
                                reduceMotion
                                    ? AnyTransition.opacity
                                    : AnyTransition.opacity.combined(with: .scale(scale: 0.98))
                            )
                    }

                    if health == .late && !running {
                        Text("ما صارت نسخة من أكثر من يوم ونص. خلّ الكمبيوتر شغّال وقت النسخة الليلية، أو اضغط «انسخ الآن».")
                            .font(.footnote)
                            .foregroundStyle(Color.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        // While one runs, or after a failed or missed one, the rows are not the backup in the headline.
                        if health == .running || health == .failed || health == .late {
                            Text("آخر نسخة مكتملة")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.secondaryText)
                        }
                        VStack(spacing: 14) {
                            SnapshotRow(symbol: "folder.fill", title: "ملفات السحابة", snapshot: backup.lastFiles)
                            SnapshotRow(symbol: "cylinder.split.1x2.fill", title: "قواعد البيانات", snapshot: backup.lastDocker)
                        }
                    }

                    if let failure = backup.failureText, !running {
                        NoticeBanner(text: failure, tone: .bad)
                    }

                    Divider()

                    VStack(spacing: 12) {
                        InfoRow(symbol: "clock.fill", title: "النسخة الجاية", value: nextText(backup.next))
                        InfoRow(
                            symbol: "externaldrive.fill",
                            title: "قرص النسخ (E)",
                            value: attachedText(backup.attached),
                            valueColor: backup.attached == false ? .statusAmberText : .secondaryText
                        )
                    }
                }

                // While a backup runs, the header and the banner show the progress, so the button steps aside.
                if !running {
                    startButton(attached: backup?.attached)
                        .transition(.opacity)
                    if let reason = blockedReason {
                        Text(reason)
                            .font(.footnote)
                            .foregroundStyle(Color.secondaryText)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                    }
                }

                if let message = model.backupMessage {
                    NoticeBanner(text: message, tone: .warning)
                        .transition(.opacity)
                }
            }
        }
        .animation(.smooth, value: running)
        .animation(.smooth, value: model.backupMessage)
        // On the card, not on the button: a poll that starts a backup removes the button but must not close the dialog.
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
                    Image(systemName: "arrow.clockwise.icloud")
                        .accessibilityHidden(true)
                }
                Text("انسخ الآن")
            }
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .cardButtonShape()
        // Not while the PC isn't answering or without drive E: the PC would only refuse. The line under it says why.
        .disabled(model.backupStarting || !model.isLive || attached == false)
        .accessibilityHint(blockedReason ?? "")
    }
}

private struct BackupHeader: View {
    /// nil = still loading (a spinner instead).
    let symbol: String?
    let color: Color
    let headline: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            // At accessibility text sizes the headline needs the whole width.
            if !typeSize.isAccessibilitySize {
                AppIconImage(name: "AppBackup", size: 44)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(color)
                        .contentTransition(.symbolEffect(.replace))
                        .accessibilityHidden(true)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(headline)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct RunningBanner: View {
    let phase: String?

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(Fmt.backupPhase(phase))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.accentColor.opacity(0.1), in: .rect(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct SnapshotRow: View {
    let symbol: String
    let title: String
    let snapshot: BackupSnapshot?
    /// Grows with Dynamic Type, like the symbol in it.
    @ScaledMetric(relativeTo: .subheadline) var iconWidth: CGFloat = 22
    @Environment(\.dynamicTypeSize) private var typeSize

    /// When it ran is what answers "did it run?", so that is the prominent line.
    private var timeText: String {
        snapshot?.at == nil ? "ما فيه نسخة للحين" : Fmt.relative(snapshot?.at)
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // Title, time and size top to bottom: nothing squeezed into a side column.
                VStack(alignment: .leading, spacing: 4) {
                    Label {
                        Text(title)
                    } icon: {
                        Image(systemName: symbol)
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.secondaryText)
                    Text(timeText)
                        .font(.body.monospacedDigit())
                    Text(Fmt.bytes(snapshot?.size))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.secondaryText)
                    errorsText
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: symbol)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline)
                            .foregroundStyle(Color.secondaryText)
                        Text(timeText)
                            .font(.body.monospacedDigit())
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Fmt.bytes(snapshot?.size))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(Color.secondaryText)
                            .contentTransition(.numericText())
                        errorsText
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Files this backup could not copy, if any.
    @ViewBuilder
    private var errorsText: some View {
        if let errors = snapshot?.errors, errors > 0 {
            Text(verbatim: "ملفات ما انتسخت: \(errors)")
                .font(.caption)
                .foregroundStyle(Color.statusAmberText)
        }
    }
}
