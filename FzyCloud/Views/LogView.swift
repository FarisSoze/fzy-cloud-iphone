import SwiftUI
import UIKit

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

/// The Events room: one continuous timeline, newest first, a day at a time.
struct LogView: View {
    @Environment(AppModel.self) private var model

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                RoomTitle("الأحداث")
                    .padding(.top, 16)
                content
                    .padding(.top, 20)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(Theme.page)
        .refreshable { await model.refresh() }
        .statusBarScrim()
    }

    @ViewBuilder
    private var content: some View {
        if !model.eventDays.isEmpty {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                // The last refresh failed: say so, so the events below don't pass for current ones.
                if let error = model.eventsError {
                    NoticeView(text: error.message + " هذي آخر أحداث وصلت.", tone: .warning)
                        .padding(.bottom, 16)
                }
                ForEach(model.eventDays) { day in
                    Section {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(day.events.enumerated()), id: \.element.id) { index, event in
                                LogRow(event: event, isLast: index == day.events.count - 1)
                            }
                        }
                        .padding(.bottom, 12)
                    } header: {
                        DayHeader(title: day.title)
                    }
                }
            }
        } else if let error = model.eventsError {
            LoadFailureView(error: error, what: "الأحداث") {
                await model.refresh()
            }
            .padding(.top, 24)
        } else if model.eventsLoaded {
            EmptyStateView(
                symbol: "tray",
                title: "ما فيه أحداث",
                message: "أول ما يصير شي على الكمبيوتر بيطلع هنا."
            ) {
                AsyncActionButton("تحديث") {
                    await model.refresh()
                }
            }
            .padding(.top, 24)
        } else {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .padding(.top, 64)
        }
    }
}

/// A day's name, pinned while its events scroll under it.
private struct DayHeader: View {
    let title: String

    init(title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.inkSecondary)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.page)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One event on the timeline: its mark on the line, the text, and the time on the far side.
struct LogRow: View {
    let event: CloudEvent
    /// Show the day too (the weekly report, where events span several days).
    let showsDay: Bool
    /// The last row of its day: the line stops at its mark.
    let isLast: Bool
    @ScaledMetric(relativeTo: .body) private var markWidth: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var typeSize

    init(event: CloudEvent, showsDay: Bool = false, isLast: Bool = false) {
        self.event = event
        self.showsDay = showsDay
        self.isLast = isLast
    }

    private var timeText: String? {
        guard let time = event.time else { return nil }
        return showsDay ? Fmt.relative(time) : Fmt.time(time)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: event.kind.symbol)
                .font(.body.weight(event.kind.isAlert ? .semibold : .regular))
                .foregroundStyle(event.kind.color)
                .frame(width: markWidth)
                .accessibilityHidden(true)

            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    eventText
                    timeLabel
                }
            } else {
                eventText
                Spacer(minLength: 8)
                timeLabel
                    .fixedSize()
            }
        }
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topLeading) {
            // The timeline: from under this mark down to the next one.
            if !isLast {
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(width: 1)
                    .padding(.top, markWidth + 4)
                    .padding(.leading, markWidth / 2 - 0.5)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.kind.spokenName): \(event.text)")
        .accessibilityValue(timeText ?? "")
    }

    private var eventText: some View {
        Text(Fmt.isolateNumbers(event.text))
            .font(.body)
            .foregroundStyle(Theme.ink)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var timeLabel: some View {
        if let timeText {
            Text(timeText)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Theme.inkSecondary)
        }
    }
}

#Preview("الأحداث") {
    LogView()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
