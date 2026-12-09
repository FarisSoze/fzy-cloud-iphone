import SwiftUI
import WidgetKit

/// The Home-screen widget: is everything fine, when the last backup ran, and the PC's mode.
/// It only reads the snapshot the app saves in the App Group after each refresh; it never talks to the PC.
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
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Timeline

struct SnapshotEntry: TimelineEntry {
    let date: Date
    /// Nil when there is nothing to read (no App Group, or the app hasn't saved anything yet).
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
        let saved = CloudSnapshot.read()
        // The widget gallery shows a sample until the app has saved a real status.
        let shown = context.isPreview && (saved == nil || saved?.paired == false) ? Self.sample : saved
        completion(SnapshotEntry(date: Date(), snapshot: shown))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        let entry = SnapshotEntry(date: now, snapshot: CloudSnapshot.read())
        // The app asks for a redraw when the status changes; this only keeps "اليوم / أمس" and the age honest.
        completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(30 * 60))))
    }
}

// MARK: - Views

struct CloudStatusView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, snapshot.paired {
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

/// No status to show: not paired yet, the App Group isn't there, or the app hasn't saved anything.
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
