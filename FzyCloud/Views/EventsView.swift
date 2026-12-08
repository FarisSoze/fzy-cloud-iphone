import SwiftUI
import UIKit

extension EventKind {
    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .bad: return "xmark.octagon.fill"
        }
    }

    var color: Color {
        switch self {
        case .ok: return .statusGreen
        case .info: return Color(uiColor: .systemBlue)
        case .warn: return .statusAmber
        case .bad: return .statusRed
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

/// الأحداث
struct EventsView: View {
    @Environment(AppModel.self) private var model
    @State private var refreshing = false

    /// Written out so the view never depends on a synthesized initializer (like BackupCard).
    init() {}

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("الأحداث")
                .toolbarTitleDisplayMode(.inline)
                .background(Color.groupedBackground)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !model.eventDays.isEmpty {
            List {
                // The last refresh failed: say so, so the events below don't pass for current ones.
                if let error = model.eventsError {
                    Section {
                        NoticeBanner(text: error.message + " هذي آخر أحداث وصلت.", tone: .warning)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                }
                ForEach(model.eventDays) { day in
                    Section {
                        ForEach(day.events) { event in
                            EventRow(event: event)
                        }
                    } header: {
                        Text(day.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.secondaryText)
                            .textCase(nil)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await model.refresh() }
        } else if let error = model.eventsError {
            LoadFailureView(error: error, what: "الأحداث") {
                await model.refresh()
            }
        } else if model.eventsLoaded {
            ContentUnavailableView {
                Label("ما فيه أحداث", systemImage: "tray")
            } description: {
                Text("أول ما يصير شي على الكمبيوتر بيطلع هنا.")
            } actions: {
                Button {
                    guard !refreshing else { return }
                    refreshing = true
                    Task {
                        await model.refresh()
                        refreshing = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        if refreshing {
                            ProgressView()
                        }
                        Text("تحديث")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(refreshing)
            }
        } else {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct EventRow: View {
    let event: CloudEvent
    /// Show the day too (used in the weekly report, where events span several days).
    var showsDay = false
    /// Grows with Dynamic Type, like the symbol in it.
    @ScaledMetric(relativeTo: .body) var iconWidth: CGFloat = 24

    private var timeText: String? {
        guard let time = event.time else { return nil }
        return showsDay ? Fmt.relative(time) : Fmt.time(time)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: event.kind.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(event.kind.color)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(Fmt.isolateNumbers(event.text))
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                if let timeText {
                    Text(timeText)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Color.secondaryText)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.kind.spokenName): \(event.text)")
        .accessibilityValue(timeText ?? "")
    }
}

#Preview("الأحداث") {
    EventsView()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
