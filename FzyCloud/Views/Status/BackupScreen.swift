import SwiftUI
import UIKit

/// النسخ الاحتياطي (a sheet, opened from the backup card on Home). In the order he asks about it: what is running
/// right now, then the last finished backup, then the schedule and the backup drive. "Now" and "last finished" are
/// two panels with their own headings, so a running backup never reads as the state of the last one.
struct BackupScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmStart = false

    init() {}

    var body: some View {
        let _ = model.today // relative times ("اليوم" / "أمس") roll over at midnight
        let backup = model.status?.backup
        // Running only while the PC answers: a status from before it stopped answering is not "running now".
        let running = model.isBackupRunning

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                nowSection(backup, running: running)
                if let backup {
                    lastSection(backup)
                    scheduleSection(backup)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Palette.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            SheetHeader("النسخ الاحتياطي") {
                dismiss()
            }
        }
        .animation(Motion.choose(Motion.out(0.32), reduceMotion: reduceMotion), value: running)
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: model.backupMessage)
        .backupStartDialog(isPresented: $confirmStart)
    }

    // MARK: Now

    @ViewBuilder
    private func nowSection(_ backup: BackupState?, running: Bool) -> some View {
        let loading = backup == nil && model.status == nil && model.statusError == nil
        let staleNote: String? = backup != nil && !model.isLive
            ? "هذي آخر حالة وصلت من الكمبيوتر، \(Fmt.relative(model.lastUpdated))"
            : nil

        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("الحين", note: staleNote)
            Panel(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    if let backup {
                        if running {
                            StateLine(health: .running)
                            RunningProgress(phase: backup.phase)
                        } else {
                            Text("ما فيه نسخ شغّال الحين")
                                .font(.subheadline)
                                .foregroundStyle(Palette.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                            BackupStartControl(confirm: $confirmStart)
                        }
                    } else {
                        HStack(spacing: 10) {
                            if loading {
                                ProgressView()
                            }
                            Text(loading ? "يجيب حالة النسخ…" : "ما وصلت بيانات النسخ من الكمبيوتر")
                                .font(.subheadline.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if let message = model.backupMessage {
                        Notice(message, tone: .warning)
                            .transition(.opacity)
                    }
                }
            }
        }
    }

    // MARK: Last finished

    @ViewBuilder
    private func lastSection(_ backup: BackupState) -> some View {
        // How the last finished backup went, whatever is running now.
        let last = backup.health(running: false)

        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("آخر نسخة مكتملة")
            Panel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        StateLine(health: last)
                        if last == .late {
                            Text(BackupWords.lateHint)
                                .font(.footnote)
                                .foregroundStyle(Palette.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let failure = backup.failureText {
                            Notice(failure, tone: .bad)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)

                    Hairline().padding(.leading, 18)

                    CopyRow(symbol: "Icon/CloudFiles", title: "ملفات السحابة", snapshot: backup.lastFiles)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)

                    Hairline().padding(.leading, 18)

                    CopyRow(symbol: "Icon/Databases", title: "قواعد البيانات", snapshot: backup.lastDocker)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                }
            }
        }
    }

    // MARK: Schedule and drive

    @ViewBuilder
    private func scheduleSection(_ backup: BackupState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("الجدول")
            Panel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ValueRow(
                        symbol: "Icon/BackupScheduled",
                        title: "النسخة الجاية",
                        value: BackupWords.nextText(backup.next)
                    )
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)

                    Hairline().padding(.leading, 18)

                    ValueRow(
                        symbol: backup.attached == false ? "Icon/DriveMissing" : "Icon/BackupDrive",
                        title: "قرص النسخ (E)",
                        value: BackupWords.attachedText(backup.attached),
                        valueInk: backup.attached == false ? Palette.inkWarn : Palette.inkMuted
                    )
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                }
            }
        }
    }
}

/// The state's badge and its sentence, as one line. One VoiceOver stop.
private struct StateLine: View {
    private let health: BackupHealth

    init(health: BackupHealth) {
        self.health = health
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            HealthBadge(health: health, size: 26)
            Text(health.headline)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
