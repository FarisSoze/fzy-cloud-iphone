import SwiftUI
import UIKit

/// The paired app: three pages under a floating dock, and Settings as a sheet.
///
/// Every page keeps its own scroll position: a page is built the first time it is opened and then stays alive,
/// hidden, while another page is in front. Switching pages is instant (done tens of times a day); only the dock's
/// selection pill moves, so the eye follows where it went.
struct AppShell: View {
    @Environment(AppModel.self) private var model
    @State private var opened: Set<AppTab> = [.home]

    init() {}

    var body: some View {
        @Bindable var model = model

        ZStack {
            page(.home) { StatusScreen() }
            page(.events) { JournalScreen() }
            page(.report) { WeekScreen() }
        }
        .overlay(alignment: .top) {
            StatusBarScrim()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Dock()
        }
        .onChange(of: model.selectedTab, initial: true) { _, tab in
            opened.insert(tab)
            if tab == .events { model.markEventsSeen() }
        }
        // A pairing link or error that arrived while Settings was open is shown once the sheet has fully closed.
        .sheet(isPresented: $model.showSettings, onDismiss: { model.settingsDidDismiss() }) {
            SettingsScreen()
                .environment(model)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
        }
    }

    @ViewBuilder
    private func page<Content: View>(_ tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        let front = model.selectedTab == tab
        if front || opened.contains(tab) {
            content()
                .opacity(front ? 1 : 0)
                .allowsHitTesting(front)
                .accessibilityHidden(!front)
                .zIndex(front ? 1 : 0)
        }
    }
}

// MARK: - Dock

private struct DockItem: Identifiable {
    let tab: AppTab
    let title: String
    let symbol: String
    let selectedSymbol: String

    var id: AppTab { tab }

    static let all: [DockItem] = [
        DockItem(tab: .home, title: "الرئيسية", symbol: "Icon/Home", selectedSymbol: "Icon/HomeSelected"),
        DockItem(tab: .events, title: "الأحداث", symbol: "Icon/Events", selectedSymbol: "Icon/EventsSelected"),
        DockItem(tab: .report, title: "التقرير", symbol: "Icon/Report", selectedSymbol: "Icon/ReportSelected")
    ]
}

/// A floating glass capsule with the three pages, and a round Settings button beside it.
private struct Dock: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var pill

    init() {}

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(DockItem.all) { item in
                    dockButton(item)
                }
            }
            .padding(5)
            .background { glass(Capsule()) }

            Button {
                model.showSettings = true
            } label: {
                FzyGlyph("Icon/Settings", size: 22, relativeTo: .title2)
                    .foregroundStyle(Color.primary)
                    .frame(width: 60, height: 60)
                    .background { glass(Circle()) }
                    .contentShape(Circle())
            }
            .buttonStyle(PressScale(scale: 0.92))
            .accessibilityLabel("الإعدادات")
            .accessibilityShowsLargeContentViewer {
                Label {
                    Text("الإعدادات")
                } icon: {
                    FzyGlyph("Icon/Settings", size: 22, relativeTo: .title2)
                }
            }
        }
        // The dock never grows past xxxLarge (it would cover the page); long-press shows the large content viewer.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .animation(reduceMotion ? nil : Motion.indicator, value: model.selectedTab)
        .sensoryFeedback(.selection, trigger: model.selectedTab)
    }

    private func dockButton(_ item: DockItem) -> some View {
        let selected = model.selectedTab == item.tab
        let unseen = item.tab == .events ? model.unseenAlerts : 0

        return Button {
            model.selectedTab = item.tab
        } label: {
            VStack(spacing: 3) {
                FzyGlyph(selected ? item.selectedSymbol : item.symbol, size: 23, relativeTo: .title2)
                    .foregroundStyle(selected ? Color.accentColor : Palette.inkMuted)
                    .frame(minHeight: 24)
                    .overlay(alignment: .topTrailing) {
                        if unseen > 0 {
                            UnseenBadge(count: unseen)
                                .offset(x: 9, y: -6)
                        }
                    }
                Text(item.title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(selected ? Color.primary : Palette.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                if selected {
                    Capsule()
                        .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                        .matchedGeometryEffect(id: "dock-pill", in: pill)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale(scale: 0.94))
        .accessibilityLabel(item.title)
        .accessibilityValue(unseen > 0 ? Fmt.counted(unseen, one: "تنبيه جديد", two: "تنبيهين جداد", few: "تنبيهات جديدة", many: "تنبيه جديد") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(item.title)
            } icon: {
                FzyGlyph(item.selectedSymbol, size: 23, relativeTo: .title2)
            }
        }
    }

    /// Frosted glass with a hairline edge and a soft drop shadow.
    private func glass<S: Shape>(_ shape: S) -> some View {
        shape
            .fill(.regularMaterial)
            .overlay {
                shape.stroke(
                    colorScheme == .dark ? Color.white.opacity(0.12) : Palette.hairline,
                    lineWidth: colorScheme == .dark ? 1 : 0.5
                )
            }
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.5 : 0.12), radius: 20, x: 0, y: 10)
    }
}

/// The count of unseen problems on the Events item.
private struct UnseenBadge: View {
    private let count: Int

    init(count: Int) {
        self.count = count
    }

    var body: some View {
        Text(verbatim: count > 99 ? "99+" : String(count))
            .font(.caption2.weight(.bold).monospacedDigit())
            .foregroundStyle(Color.white)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(Palette.badge, in: Capsule())
            .fixedSize()
            .accessibilityHidden(true)
    }
}
