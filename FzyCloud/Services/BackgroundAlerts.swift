import BackgroundTasks
import Foundation
import UserNotifications

/// Local notifications posted by the app itself (the instant alerts come through ntfy).
enum LocalAlerts {
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// Notifications are turned off for this app in the iPhone Settings.
    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Posts alerts for new problems. Identifiers come from the events, so a repeated run replaces a notification
    /// instead of adding a second copy. The oldest goes first, so the newest ends up on top.
    static func post(_ events: [CloudEvent]) async {
        let center = UNUserNotificationCenter.current()
        let alerts = events.filter { $0.kind.isAlert }
        guard let newest = alerts.first else { return }

        // iOS already shows the app's name and icon on every notification, so the title says what happened.
        if alerts.count > 3 {
            let content = UNMutableNotificationContent()
            content.title = "فيه " + Fmt.counted(
                alerts.count,
                one: "تنبيه جديد",
                two: "تنبيهين جداد",
                few: "تنبيهات جديدة",
                many: "تنبيه جديد"
            )
            content.body = newest.text
            content.sound = .default
            content.userInfo = ["link": "fzycloud://events"]
            let request = UNNotificationRequest(identifier: "fzy-summary-\(newest.id)", content: content, trigger: nil)
            try? await center.add(request)
            return
        }

        for event in alerts.reversed() {
            let content = UNMutableNotificationContent()
            content.title = event.kind == .bad ? "مشكلة" : "تنبيه"
            content.body = event.text
            content.sound = .default
            content.userInfo = ["link": "fzycloud://events"]
            let request = UNNotificationRequest(identifier: "fzy-\(event.id)", content: content, trigger: nil)
            try? await center.add(request)
        }
    }
}

/// Background refresh (`BGAppRefreshTask`): iOS decides when it runs. While paired it refreshes the status and the
/// widget's snapshot (and redraws the widget); with the opt-in alerts on it also fetches recent events and alerts on
/// new problems. Every run schedules the next one.
enum BackgroundRefresh {
    /// Must be listed in BGTaskSchedulerPermittedIdentifiers (project.yml), so it is read from there.
    static let taskID: String = {
        let permitted = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        return permitted?.first ?? "io.github.farissoze.fzycloud.refresh"
    }()

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Not available (simulator, Background App Refresh off). Settings says so when it is off.
        }
    }

    static func cancel() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
    }

    @MainActor
    static func run() async {
        guard Prefs.server != nil, Keychain.readToken() != nil else { return }
        schedule()

        // The widget: a fresh status, saved and redrawn (the same model the app's screens use).
        await AppEnvironment.model.refreshInBackground()

        guard Prefs.backgroundAlerts, let server = Prefs.server, let token = Keychain.readToken() else { return }

        let client = APIClient(baseURL: server, token: token)
        guard let events = try? await client.events(limit: 20) else { return }

        let since = max(Prefs.lastNotified ?? .distantPast, Prefs.lastSeenEvents ?? .distantPast)
        let fresh = events.filter { event in
            guard event.kind.isAlert, let time = event.time else { return false }
            return time > since
        }
        guard !fresh.isEmpty else { return }

        // Remember first: if iOS ends this task while posting, the next run must not alert again.
        if let newest = fresh.compactMap({ $0.time }).max() {
            Prefs.lastNotified = newest
        }
        await LocalAlerts.post(fresh)
    }
}
