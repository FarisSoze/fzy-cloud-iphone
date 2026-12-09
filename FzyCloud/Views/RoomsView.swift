import SwiftUI

/// The paired app: three rooms (Home, Events, the weekly Report) behind a floating dock, Settings as a sheet over them.
/// A room is built the first time it is opened and then kept, so it keeps its scroll position.
struct RoomsView: View {
    @Environment(AppModel.self) private var model
    @State private var opened: Set<AppTab> = []

    init() {}

    var body: some View {
        @Bindable var model = model

        ZStack {
            room(.home) { NowView() }
            room(.events) { LogView() }
            room(.report) { WeekView() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            RoomDock()
        }
        .background(Theme.page.ignoresSafeArea())
        .onChange(of: model.selectedTab, initial: true) { _, tab in
            opened.insert(tab)
            if tab == .events { model.markEventsSeen() }
        }
        // A pairing link or error that arrived while Settings was open is shown once the sheet has fully closed.
        .sheet(isPresented: $model.showSettings, onDismiss: { model.settingsDidDismiss() }) {
            SettingsSheet()
                .environment(model)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
        }
    }

    @ViewBuilder
    private func room<Content: View>(_ tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        let selected = model.selectedTab == tab
        if selected || opened.contains(tab) {
            content()
                .opacity(selected ? 1 : 0)
                .allowsHitTesting(selected)
                .accessibilityHidden(!selected)
                .zIndex(selected ? 1 : 0)
        }
    }
}

/// The floating dock: a quiet surface, the open room on a raised step that slides between the three.
/// Icons only at accessibility text sizes, with the name in the large content viewer (press and hold).
private struct RoomDock: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var selection

    init() {}

    var body: some View {
        HStack(spacing: 4) {
            item(.home, title: "الرئيسية", symbol: "Icon/Home", selectedSymbol: "Icon/HomeSelected", badge: 0)
            item(.events, title: "الأحداث", symbol: "Icon/Events", selectedSymbol: "Icon/EventsSelected", badge: model.unseenAlerts)
            item(.report, title: "التقرير", symbol: "Icon/Report", selectedSymbol: "Icon/ReportSelected", badge: 0)
        }
        .padding(6)
        .background(Theme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 16, x: 0, y: 6)
        .frame(maxWidth: 420)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private func item(_ tab: AppTab, title: String, symbol: String, selectedSymbol: String, badge: Int) -> some View {
        let selected = model.selectedTab == tab
        let compact = typeSize.isAccessibilitySize

        return Button {
            guard model.selectedTab != tab else { return }
            withAnimation(reduceMotion ? nil : Motion.standard) {
                model.selectedTab = tab
            }
        } label: {
            VStack(spacing: 2) {
                FzyGlyph(selected ? selectedSymbol : symbol, size: compact ? 22 : 17, relativeTo: compact ? .title2 : .body)
                    .frame(height: compact ? nil : 24)
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text(verbatim: badge > 99 ? "99+" : String(badge))
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(Theme.badge, in: .capsule)
                                .fixedSize()
                                .padding(.top, -6)
                                .padding(.trailing, -12)
                        }
                    }
                if !compact {
                    Text(title)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(selected ? Theme.ink : Theme.inkSecondary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Theme.raised)
                        .matchedGeometryEffect(id: "selection", in: selection)
                }
            }
            .contentShape(.rect(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(badge > 0 ? Fmt.counted(badge, one: "تنبيه جديد", two: "تنبيهين جداد", few: "تنبيهات جديدة", many: "تنبيه جديد") : "")
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(title)
            } icon: {
                FzyGlyph(symbol)
            }
        }
    }
}
