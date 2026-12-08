import SwiftUI
import UIKit

extension EventKind {
    /// The kind's shape, so it reads without colour too.
    var symbol: String {
        switch self {
        case .ok: return "checkmark"
        case .info: return "info"
        case .warn: return "exclamationmark"
        case .bad: return "xmark"
        }
    }

    var fill: Color {
        switch self {
        case .ok: return Palette.good
        case .info: return Color(uiColor: .systemBlue)
        case .warn: return Palette.warn
        case .bad: return Palette.bad
        }
    }

    var ink: Color {
        switch self {
        case .ok: return Palette.inkGood
        case .info: return Color.accentColor
        case .warn: return Palette.inkWarn
        case .bad: return Palette.inkBad
        }
    }

    /// Spoken by VoiceOver before the event text.
    var spokenName: String {
        switch self {
        case .ok: return "تم"
        case .info: return "معلومة"
        case .warn: return "تنبيه"
        case .bad: return "مشكلة"
        }
    }
}

/// Events grouped by day: اليوم / أمس / date. Built by the model (`AppModel.eventDays`), not in a view body.
struct EventDay: Identifiable, Equatable {
    let id: String
    let title: String
    let events: [CloudEvent]

    static func group(_ events: [CloudEvent]) -> [EventDay] {
        let calendar = Fmt.calendar
        var order: [Date] = []
        var buckets: [Date: [CloudEvent]] = [:]
        var undated: [CloudEvent] = []

        for event in events {
            guard let time = event.time else {
                undated.append(event)
                continue
            }
            let day = calendar.startOfDay(for: time)
            if buckets[day] == nil { order.append(day) }
            buckets[day, default: []].append(event)
        }

        order.sort(by: >)
        var days = order.map { day in
            EventDay(
                id: String(Int(day.timeIntervalSince1970)),
                title: Fmt.dayTitle(day),
                events: buckets[day] ?? []
            )
        }
        if !undated.isEmpty {
            days.append(EventDay(id: "undated", title: "بدون وقت", events: undated))
        }
        return days
    }
}

/// الأحداث: a timeline, newest first, one panel per day.
struct JournalScreen: View {
    @Environment(AppModel.self) private var model

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                ScreenTitle("الأحداث", subtitle: "كل اللي صار في سحابة البيت، الأحدث فوق.")
                content
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .refreshable { await model.refresh() }
        .background {
            GlowBackdrop(tint: Color.accentColor)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !model.eventDays.isEmpty {
            // The last refresh failed: say so, so the events below don't pass for current ones.
            if let error = model.eventsError {
                Notice(error.message + " هذي آخر أحداث وصلت.", tone: .warning)
            }
            ForEach(model.eventDays) { day in
                VStack(alignment: .leading, spacing: 10) {
                    Text(day.title)
                        .font(.headline)
                        .padding(.horizontal, 4)
                        .accessibilityAddTraits(.isHeader)
                    Panel(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(day.events.enumerated()), id: \.element.id) { index, event in
                                TimelineRow(
                                    event: event,
                                    showsDay: false,
                                    isFirst: index == 0,
                                    isLast: index == day.events.count - 1
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                    }
                }
            }
        } else if let error = model.eventsError {
            LoadFailure(error: error, what: "الأحداث") {
                await model.refresh()
            }
        } else if model.eventsLoaded {
            EmptyState(
                symbol: "tray",
                title: "ما فيه أحداث",
                message: "أول ما يصير شي على الكمبيوتر بيطلع هنا.",
                actionTitle: "تحديث",
                action: { await model.refresh() }
            )
        } else {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, minHeight: 240)
        }
    }
}

/// One event on a vertical rail: a coloured node with the kind's shape, the text, and its time.
/// The rail joins the nodes of one day; it is drawn only between rows, never past the first or last.
struct TimelineRow: View {
    private let event: CloudEvent
    /// Show the day too (the weekly report spans several days).
    private let showsDay: Bool
    private let isFirst: Bool
    private let isLast: Bool
    @ScaledMetric(relativeTo: .body) private var node: CGFloat = 28

    init(event: CloudEvent, showsDay: Bool, isFirst: Bool, isLast: Bool) {
        self.event = event
        self.showsDay = showsDay
        self.isFirst = isFirst
        self.isLast = isLast
    }

    private var timeText: String? {
        guard let time = event.time else { return nil }
        return showsDay ? Fmt.relative(time) : Fmt.time(time)
    }

    var body: some View {
        let nodeSize = min(node, 44)

        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(isFirst ? Color.clear : Palette.hairline)
                    .frame(width: 1.5, height: 14)
                Image(systemName: event.kind.symbol)
                    .font(.system(size: nodeSize * 0.42, weight: .bold))
                    .foregroundStyle(event.kind.ink)
                    .frame(width: nodeSize, height: nodeSize)
                    .background(event.kind.fill.opacity(0.16), in: Circle())
                Rectangle()
                    .fill(isLast ? Color.clear : Palette.hairline)
                    .frame(width: 1.5)
                    .frame(maxHeight: .infinity)
            }
            .frame(width: nodeSize)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(Fmt.isolateNumbers(event.text))
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                if let timeText {
                    Text(timeText)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Palette.inkMuted)
                }
            }
            .padding(.top, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.kind.spokenName): \(event.text)")
        .accessibilityValue(timeText ?? "")
    }
}
