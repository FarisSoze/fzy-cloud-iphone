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
    private static let scheduleAnchor = "schedule"

    init() {}

    var body: some View {
        let _ = model.today // relative times ("اليوم" / "أمس") roll over at midnight
        let backup = model.status?.backup
        // Running only while the PC answers: a status from before it stopped answering is not "running now".
        let running = model.isBackupRunning

        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    nowSection(backup, running: running)
                    if let backup {
                        lastSection(backup)
                        scheduleSection(backup)
                            .id(Self.scheduleAnchor)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .task {
                // Simulator screenshots of the clock: open at the schedule. Never outside demo screens.
                guard model.demoScreen?.showsClock == true else { return }
                try? await Task.sleep(for: .milliseconds(600))
                proxy.scrollTo(Self.scheduleAnchor, anchor: .top)
            }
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

    /// The clock with its two times, then the backup drive. Each time is written once, in its row under the dial;
    /// the dial only places it in the day.
    @ViewBuilder
    private func scheduleSection(_ backup: BackupState) -> some View {
        let lastAt = backup.lastFiles?.at
        // Only a run that is still ahead gets a mark: one that has passed would look scheduled.
        let nextAt = backup.next.flatMap { $0 > Date() ? $0 : nil }
        let nextValue: String = {
            if let nextAt { return BackupWords.whenText(nextAt) }
            if backup.next != nil { return "فات موعدها" }
            return "ما فيه موعد محدد"
        }()

        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("الجدول")
            Panel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(spacing: 8) {
                        Text("الساعة بنظام 24 ساعة")
                            .font(.footnote)
                            .foregroundStyle(Palette.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        BackupClock(last: lastAt, next: nextAt)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 12)
                    // One stop that names the picture. The times themselves are read once, from the rows below.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("ساعة مواعيد النسخ، بنظام 24 ساعة")
                    .accessibilityAddTraits(.isImage)

                    Hairline().padding(.leading, 18)

                    ScheduleRow(
                        title: "آخر نسخة ناجحة",
                        value: lastAt.map { BackupWords.whenText($0) } ?? "ما فيه للحين"
                    ) {
                        BackupClockMark(.last, present: lastAt != nil)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)

                    Hairline().padding(.leading, 18)

                    ScheduleRow(title: "النسخة الجاية", value: nextValue) {
                        BackupClockMark(.next, present: nextAt != nil)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)

                    Hairline().padding(.leading, 18)

                    ScheduleRow(
                        title: "قرص النسخ (E)",
                        value: BackupWords.attachedText(backup.attached),
                        valueInk: backup.attached == false ? Palette.inkWarn : Palette.inkMuted
                    ) {
                        FzyGlyph(backup.attached == false ? "Icon/DriveMissing" : "Icon/BackupDrive", size: 16, relativeTo: .body)
                            .foregroundStyle(backup.attached == false ? Palette.inkWarn : Palette.inkMuted)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                }
            }
        }
    }
}

/// A row of the schedule panel: a small mark (the clock's swatch, or the drive's icon) in a fixed slot so the names
/// line up, the name, and its value. The value goes under the name at accessibility sizes. One VoiceOver stop.
private struct ScheduleRow<Mark: View>: View {
    private let title: String
    private let value: String
    private let valueInk: Color
    private let mark: Mark
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var slot: CGFloat = 18
    /// About the height of a capital in the body font: the mark is centred on the first line of the name.
    @ScaledMetric(relativeTo: .body) private var capHeight: CGFloat = 12

    init(title: String, value: String, valueInk: Color = Palette.inkMuted, @ViewBuilder mark: () -> Mark) {
        self.title = title
        self.value = value
        self.valueInk = valueInk
        self.mark = mark()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            mark
                .frame(width: slot)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + capHeight / 2 }
                .accessibilityHidden(true)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(value)
                        .foregroundStyle(valueInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            } else {
                Text(title)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(value)
                    .foregroundStyle(valueInk)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            }
        }
        .font(.body)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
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
