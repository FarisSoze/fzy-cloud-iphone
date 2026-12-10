import SwiftUI
import WidgetKit

/// The Lock Screen sizes of the status widget. iOS draws them in one colour, so the state is told by the symbol's
/// shape (tick, exclamation mark, cross, pause, crossed-out cloud), not by colour.
struct LockScreenStatus: View {
    let snapshot: CloudSnapshot?
    let now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        default: inline
        }
    }

    private var paired: Bool { snapshot?.paired == true }

    private var symbol: String {
        guard let snapshot, paired else { return "icloud" }
        switch snapshot.tone {
        case .good: return "checkmark.icloud.fill"
        case .warning: return "exclamationmark.icloud.fill"
        case .bad: return "xmark.icloud.fill"
        case .neutral: return snapshot.live ? "pause.circle.fill" : "icloud.slash.fill"
        }
    }

    private var title: String {
        guard let snapshot, paired else { return "افتح Fzy Cloud" }
        return snapshot.title
    }

    private var backupLine: String? {
        guard let snapshot, paired else { return nil }
        guard let date = snapshot.lastBackup else { return "ما فيه نسخة للحين" }
        return "آخر نسخة \(CloudSnapshot.relative(date, now: now))"
    }

    private var spoken: String {
        [title, backupLine].compactMap { $0 }.joined(separator: "، ")
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .semibold))
                .widgetAccentable()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.headline)
                    .widgetAccentable()
                Text("Fzy Cloud")
                    .font(.headline)
                    .widgetAccentable()
            }
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let backupLine {
                Text(snapshot?.backupFailed == true ? "فشلت آخر نسخة" : backupLine)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var inline: some View {
        Label(title, systemImage: symbol)
            .accessibilityLabel(spoken)
    }
}
