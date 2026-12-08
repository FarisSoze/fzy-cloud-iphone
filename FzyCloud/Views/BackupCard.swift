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

    /// The state's shape, so it reads without colour too.
    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .late: return "exclamationmark.circle.fill"
        case .failed: return "xmark.circle.fill"
        case .running: return "arrow.triangle.2.circlepath"
        case .unknown: return "minus.circle.fill"
        }
    }

    /// The card's headline: the answer to "did last night's backup run?".
    var headline: String {
        switch self {
        case .ok: return "آخر نسخة سليمة"
        case .late: return "النسخة متأخرة"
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

                    VStack(spacing: 14) {
                        SnapshotRow(symbol: "folder.fill", title: "ملفات السحابة", snapshot: backup.lastFiles)
                        SnapshotRow(symbol: "cylinder.split.1x2.fill", title: "قواعد البيانات", snapshot: backup.lastDocker)
                    }

                    if let failure = backup.failureText, !running {
                        NoticeBanner(text: failure, tone: .bad)
                    }

                    Divider()

                    VStack(spacing: 12) {
                        InfoRow(symbol: "clock", title: "النسخة الجاية", value: Fmt.relative(backup.next))
                        InfoRow(
                            symbol: "externaldrive.fill",
                            title: "قرص النسخ (E)",
                            value: attachedText(backup.attached),
                            valueColor: backup.attached == false ? .statusAmberText : .secondary
                        )
                    }
                }

                startButton(running: running, attached: backup?.attached)

                if backup?.attached == false && !running {
                    Text("وصّل قرص النسخ E بالكمبيوتر عشان تقدر تنسخ.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }

                if let message = model.backupMessage {
                    NoticeBanner(text: message, tone: .warning)
                        .transition(.opacity)
                }
            }
        }
        .animation(.smooth, value: running)
        .animation(.smooth, value: model.backupMessage)
        .sensoryFeedback(.success, trigger: model.backupStartCount)
        .sensoryFeedback(trigger: model.backupMessage) { _, new in
            new == nil ? nil : SensoryFeedback.warning
        }
    }

    private func attachedText(_ attached: Bool?) -> String {
        switch attached {
        case .some(true): return "موصول"
        case .some(false): return "مو موصول"
        case .none: return "—"
        }
    }

    private func startButton(running: Bool, attached: Bool?) -> some View {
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
        // Not while it runs, while the PC isn't answering, or without drive E: the PC would only refuse.
        .disabled(running || model.backupStarting || !model.isLive || attached == false)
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
            Text("بينسخ ملفات السحابة على قرص النسخ E. ممكن ياخذ وقت، والسحابة تكمل شغلها عادي. قواعد البيانات تنسخ مع النسخة الليلية.")
        }
    }
}

private struct BackupHeader: View {
    /// nil = still loading (a spinner instead).
    let symbol: String?
    let color: Color
    let headline: String

    var body: some View {
        HStack(spacing: 12) {
            AppIconImage(name: "AppBackup", size: 44)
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

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            // When it ran is what answers "did it run?", so that is the prominent line.
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(snapshot?.at == nil ? "ما فيه نسخة للحين" : Fmt.relative(snapshot?.at))
                    .font(.body.monospacedDigit())
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.bytes(snapshot?.size))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                if let errors = snapshot?.errors, errors > 0 {
                    Text(verbatim: "أخطاء: \(errors)")
                        .font(.caption)
                        .foregroundStyle(Color.statusAmberText)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
