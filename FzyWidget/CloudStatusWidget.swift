import SwiftUI
import WidgetKit

/// The Home-screen and Lock Screen widget: is everything fine, when the last backup ran, and the PC's mode.
/// It fetches the status itself (`StatusFetch`, with the read-only key the app saved) about every 15–30 minutes, as iOS
/// allows, and falls back to the last snapshot saved in the App Group when the PC doesn't answer.
@main
struct FzyWidgetBundle: WidgetBundle {
    var body: some Widget {
        CloudStatusWidget()
    }
}

struct CloudStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CloudSnapshot.widgetKind, provider: SnapshotProvider()) { entry in
            CloudStatusView(entry: entry)
        }
        .configurationDisplayName("حالة السحابة")
        .description("كل شيء شغّال؟ متى آخر نسخة؟ وعلى أي وضع الكمبيوتر.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Timeline

struct SnapshotEntry: TimelineEntry {
    let date: Date
    /// Nil when there is nothing to show: no widget key and no saved status (not paired, or no App Group).
    let snapshot: CloudSnapshot?
}

struct SnapshotProvider: TimelineProvider {
    static let sample = CloudSnapshot(
        paired: true,
        tone: .good,
        title: "كل شيء شغّال",
        live: true,
        lastBackup: Date().addingTimeInterval(-5 * 3600),
        backupFailed: false,
        mode: "normal",
        photosPaused: false,
        updatedAt: Date()
    )

    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        // The widget gallery: the saved status, or a sample until there is one. Never the network.
        if context.isPreview {
            completion(SnapshotEntry(date: Date(), snapshot: Self.savedSnapshot() ?? Self.sample))
            return
        }
        Task {
            completion(await Self.load())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        Task {
            let entry = await Self.load()
            // iOS decides the real time (roughly every 15–30 minutes); the app also asks for a redraw when it has news.
            completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(15 * 60))))
        }
    }

    /// The last status saved by the app or by this widget (nil when there is none, or it is from an unpaired phone).
    private static func savedSnapshot() -> CloudSnapshot? {
        guard let snapshot = CloudSnapshot.read(), snapshot.paired else { return nil }
        return snapshot
    }

    /// Fetches the status with the widget's key and saves it; on failure shows the last saved one, marked not live.
    private static func load() async -> SnapshotEntry {
        let now = Date()
        let saved = savedSnapshot()
        // No key: nothing is paired ("افتح التطبيق"), or the PC can't give one yet and the app's own snapshot is all there is.
        guard let auth = WidgetAuth.read() else {
            return SnapshotEntry(date: now, snapshot: saved)
        }

        switch await StatusFetch.status(auth) {
        case .status(var status):
            let memory = status.hideStaleBackupError(known: saved?.backupErrorText, seen: saved?.backupErrorSeen, now: now)
            guard var fresh = CloudSnapshot.make(status: status, problem: nil, updatedAt: now) else {
                return SnapshotEntry(date: now, snapshot: notLive(saved, problem: .other))
            }
            fresh.backupErrorText = memory.text
            fresh.backupErrorSeen = memory.seen
            // Unpaired while the request ran: the app removed the files, so don't bring the status back.
            if WidgetAuth.read()?.token == auth.token {
                CloudSnapshot.write(fresh)
            }
            return SnapshotEntry(date: now, snapshot: fresh)
        case .rejected:
            // Tell the app (unless it has saved a new key meanwhile); it asks the PC for a new one.
            if var current = WidgetAuth.read(), current.token == auth.token {
                current.rejected = true
                WidgetAuth.write(current)
            }
            return SnapshotEntry(date: now, snapshot: notLive(saved, problem: .other))
        case .failed(let problem):
            return SnapshotEntry(date: now, snapshot: notLive(saved, problem: problem))
        }
    }

    /// The last saved status marked not live; with nothing saved yet, why there is nothing to show.
    private static func notLive(_ saved: CloudSnapshot?, problem: StatusProblem) -> CloudSnapshot? {
        if var shown = saved {
            shown.live = false
            return shown
        }
        return CloudSnapshot.make(status: nil, problem: problem, updatedAt: nil)
    }
}

// MARK: - Views

struct CloudStatusView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    private var isLockScreen: Bool {
        family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
    }

    var body: some View {
        Group {
            if isLockScreen {
                LockScreenStatus(snapshot: entry.snapshot, now: entry.date)
            } else if let snapshot = entry.snapshot, snapshot.paired {
                if family == .systemMedium {
                    MediumStatus(snapshot: snapshot, now: entry.date)
                } else {
                    SmallStatus(snapshot: snapshot, now: entry.date)
                }
            } else {
                OpenAppPrompt()
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .containerBackground(for: .widget) {
            Color("Surface")
        }
        .widgetURL(URL(string: "fzycloud://home"))
    }
}

/// Words and pictures shared by both sizes.
private struct SnapshotFacts {
    let snapshot: CloudSnapshot
    let now: Date

    /// Older than two hours: the widget says how old instead of looking live.
    var isOld: Bool {
        guard let updated = snapshot.updatedAt else { return true }
        return now.timeIntervalSince(updated) > 2 * 3600
    }

    var medallion: String {
        switch snapshot.tone {
        case .good: return "Status/Good"
        case .warning: return "Status/Warning"
        case .bad: return "Status/Problem"
        case .neutral: return snapshot.live ? "Status/Paused" : "Status/Unreachable"
        }
    }

    var backupText: String {
        guard let date = snapshot.lastBackup else { return "ما فيه نسخة للحين" }
        return CloudSnapshot.relative(date, now: now)
    }

    var updatedText: String? {
        guard let updated = snapshot.updatedAt else { return nil }
        return "آخر تحديث \(CloudSnapshot.relative(updated, now: now))"
    }

    var spoken: String {
        var parts = [snapshot.title, "آخر نسخة \(backupText)"]
        if snapshot.backupFailed { parts.append("فشلت آخر نسخة") }
        parts.append("وضع الكمبيوتر \(snapshot.modeTitle)")
        if snapshot.photosPaused { parts.append("معالجة الصور موقفة") }
        if isOld, let updatedText { parts.append(updatedText) }
        return parts.joined(separator: "، ")
    }
}

private struct SmallStatus: View {
    let snapshot: CloudSnapshot
    let now: Date

    var body: some View {
        let facts = SnapshotFacts(snapshot: snapshot, now: now)

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                Image(facts.medallion)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 38, height: 38)
                Spacer(minLength: 0)
                if snapshot.photosPaused {
                    Image("Icon/StatusPaused")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                        .foregroundStyle(Color("InkMuted"))
                }
            }
            Spacer(minLength: 6)
            Text(snapshot.title)
                .font(.headline)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
            Text("آخر نسخة \(facts.backupText)")
                .font(.caption)
                .foregroundStyle(snapshot.backupFailed ? Color("InkBad") : Color("InkMuted"))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(facts.isOld ? (facts.updatedText ?? "") : "الوضع: \(snapshot.modeTitle)")
                .font(.caption)
                .foregroundStyle(facts.isOld ? Color("InkWarn") : Color("InkMuted"))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(facts.spoken)
    }
}

private struct MediumStatus: View {
    let snapshot: CloudSnapshot
    let now: Date

    var body: some View {
        let facts = SnapshotFacts(snapshot: snapshot, now: now)

        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Image(facts.medallion)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 42, height: 42)
                Spacer(minLength: 4)
                Text(snapshot.title)
                    .font(.title3.weight(.bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                if let updated = facts.updatedText {
                    Text(updated)
                        .font(.caption2)
                        .foregroundStyle(facts.isOld ? Color("InkWarn") : Color("InkMuted"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Rectangle()
                .fill(Color("Hairline"))
                .frame(width: 0.5)
                .frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 10) {
                WidgetFact(
                    title: "آخر نسخة",
                    value: snapshot.backupFailed ? "فشلت · \(facts.backupText)" : facts.backupText,
                    ink: snapshot.backupFailed ? Color("InkBad") : Color.primary
                )
                WidgetFact(title: "وضع الكمبيوتر", value: snapshot.modeTitle, ink: Color.primary)
                if snapshot.photosPaused {
                    WidgetFact(title: "معالجة الصور", value: "موقفة", ink: Color("InkWarn"))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(facts.spoken)
    }
}

private struct WidgetFact: View {
    let title: String
    let value: String
    let ink: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Color("InkMuted"))
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}

/// Nothing to show: no widget key and no saved status (not paired yet, unpaired, or the App Group isn't there).
private struct OpenAppPrompt: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image("Icon/BrandMark")
                .resizable()
                .scaledToFit()
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
            Spacer(minLength: 4)
            Text("افتح التطبيق")
                .font(.headline)
            Text("عشان تطلع حالة السحابة هنا.")
                .font(.caption)
                .foregroundStyle(Color("InkMuted"))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}
