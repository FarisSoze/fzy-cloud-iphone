import SwiftUI

/// Home, Events and the weekly Report. Settings opens as a sheet from Home.
struct MainTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        TabView(selection: $model.selectedTab) {
            HomeView()
                .tabItem { Label("الرئيسية", systemImage: "house.fill") }
                .tag(AppTab.home)

            EventsView()
                .tabItem { Label("الأحداث", systemImage: "bell.fill") }
                .tag(AppTab.events)
                .badge(model.unseenAlerts)

            ReportView()
                .tabItem { Label("التقرير", systemImage: "chart.bar.doc.horizontal") }
                .tag(AppTab.report)
        }
        .onChange(of: model.selectedTab, initial: true) { _, tab in
            if tab == .events { model.markEventsSeen() }
        }
        // A pairing link or error that arrived while Settings was open is shown once the sheet has fully closed.
        .sheet(isPresented: $model.showSettings, onDismiss: { model.settingsDidDismiss() }) {
            SettingsView()
                .environment(model)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
        }
    }
}
