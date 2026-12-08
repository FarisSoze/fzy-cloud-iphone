import SwiftUI

/// Welcome when not paired, the tabs when paired. Also owns deep links, the refresh loop and pairing alerts.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model

        ZStack {
            if model.isPaired {
                RoomsView()
                    .transition(.opacity)
            } else {
                WelcomeScreen()
                    .transition(.opacity)
            }
        }
        .animation(Motion.standard, value: model.isPaired)
        .overlay {
            ZStack {
                if model.isPaired && model.isPairing {
                    PairingOverlay()
                        .transition(.opacity)
                }
            }
            .animation(Motion.quick, value: model.isPairing)
        }
        .onOpenURL { url in
            model.handle(url: url)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            model.scenePhaseChanged(phase)
        }
        .task(id: RefreshKey(
            active: scenePhase == .active,
            paired: model.isPaired,
            demo: model.isDemo,
            fast: model.isBackupRunning
        )) {
            await refreshLoop()
        }
        .alert(
            "تبي تربط الجوال من جديد؟",
            isPresented: $model.isConfirmingPair,
            presenting: model.pendingPair
        ) { link in
            Button("اربط") { model.confirmPair(link) }
            Button("إلغاء", role: .cancel) { model.cancelPendingPair() }
        } message: { link in
            Text("هذا الجوال مربوط الحين. الربط الجديد مع \(link.server.host ?? link.server.absoluteString) بيحل محل القديم.")
        }
        .alert("ما تم الربط", isPresented: $model.isShowingPairFailure) {
            Button("تمام", role: .cancel) { model.clearPairingError() }
        } message: {
            Text(model.pairingFailure ?? "")
        }
        .sensoryFeedback(.success, trigger: model.pairSuccessCount)
        // The whole screen switches to the tabs: VoiceOver hears why.
        .onChange(of: model.pairSuccessCount) {
            AccessibilityNotification.Announcement("تم ربط الجوال").post()
        }
        .sensoryFeedback(trigger: model.pairingFailure) { _, new in
            new == nil ? nil : SensoryFeedback.error
        }
    }

    /// Refreshes now, then every 30 s. While a backup runs: the status every 4 s, the events at most every 30 s.
    /// Restarts when its key changes.
    private func refreshLoop() async {
        guard scenePhase == .active, model.isPaired else { return }
        while !Task.isCancelled {
            let eventsAge = Date().timeIntervalSince(model.eventsFetchedAt ?? .distantPast)
            await model.refresh(events: !model.isBackupRunning || eventsAge >= 30)
            let seconds: Double = model.isBackupRunning ? 4 : 30
            do {
                try await Task.sleep(for: .seconds(seconds))
            } catch {
                return
            }
        }
    }
}

private struct RefreshKey: Equatable {
    var active: Bool
    var paired: Bool
    var demo: Bool
    var fast: Bool
}

/// Covers the screen while a re-pair runs; VoiceOver stays inside it.
private struct PairingOverlay: View {
    init() {}

    var body: some View {
        ZStack {
            Color.black.opacity(0.24)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.large)
                Text("جاري الربط…")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 28)
            .background(Theme.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.12), radius: 24, x: 0, y: 8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isModal)
        .onAppear {
            AccessibilityNotification.Announcement("جاري الربط").post()
        }
    }
}
