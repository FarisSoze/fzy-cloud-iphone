import Foundation
import Observation
import SwiftUI
import UIKit

enum AppTab: Hashable {
    case home, events, report
}

/// `-screen <name>` for simulator screenshots. Besides the healthy screens: offline = Home with the PC not answering
/// (the last status kept), cloudoff = the cloud turned off, problems = an app down, drive E unplugged and a failed backup.
enum DemoScreen: String {
    case welcome, home, backup, events, report, settings, offline, cloudoff, problems
}

enum PairingState: Equatable {
    case idle
    case working
    case failed(String)
}

/// What the big header on Home says.
struct HeaderState: Equatable {
    var tone: StatusTone
    var title: String
    var subtitle: String?
    /// Show "جرّب مرة ثانية" (the status could not be fetched).
    var canRetry = false
    /// The first status hasn't arrived yet: a spinner instead of the status symbol.
    var loading = false
}

/// What an app tile on Home shows next to the app's name.
enum TileState: Equatable {
    case up, down, unknown
    /// The owner turned the cloud off on purpose.
    case cloudOff
    /// The nightly backup stops the apps for a few minutes while it copies the databases.
    case backupPause
}

/// One app tile on Home.
struct AppTileInfo: Identifiable, Equatable {
    let app: CloudApp
    let state: TileState
    let installed: Bool
    /// The website, once the PC has sent it (`apps[].url`). The app keeps no addresses of its own.
    let url: URL?

    var id: String { app.rawValue }
}

/// The single source of truth for the app: pairing, live status, events, weekly report, settings.
@Observable
@MainActor
final class AppModel {
    static let unpairedNotice = "انفصل هذا الجوال عن الكمبيوتر. اربطه من جديد من برنامج Fzy\u{00A0}Cloud على الكمبيوتر."

    /// What to show once the Settings sheet has finished closing (an alert can't appear while the sheet covers the screen).
    private enum AfterSettings {
        case confirmPair(PairLink)
        case failure(String)
    }

    // MARK: Session

    private(set) var isPaired = false
    private(set) var isDemo = false
    private(set) var demoScreen: DemoScreen?
    private(set) var serverURL: URL?
    private(set) var deviceName = "iPhone"
    @ObservationIgnored private var token: String?

    // MARK: Navigation

    var selectedTab: AppTab = .home
    var showSettings = false

    // MARK: Data

    private(set) var status: CloudStatus?
    private(set) var statusError: APIError?
    private(set) var lastUpdated: Date?
    /// Numbers the status requests, so an older answer (say "running") can't land after a newer one.
    @ObservationIgnored private var statusRequest = 0
    /// A backup is running on the PC and the PC is answering. Stored (not computed from `status`) so views that only
    /// need this flag don't redraw on every poll.
    private(set) var isBackupRunning = false
    private(set) var events: [CloudEvent] = []
    /// `events` grouped by day ("اليوم" / "أمس" / date); rebuilt after each refresh and when the day changes.
    private(set) var eventDays: [EventDay] = []
    private(set) var eventsError: APIError?
    private(set) var eventsLoaded = false
    @ObservationIgnored private(set) var eventsFetchedAt: Date?
    private(set) var report: WeeklyReport?
    private(set) var reportHistory: [ReportRef] = []
    private(set) var reportError: APIError?
    private(set) var reportLoaded = false
    private(set) var reportLoading = false
    /// Loading a different week than the one on screen (shows a spinner over it).
    private(set) var reportSwitching = false
    /// The week picked from "التقارير السابقة"; nil = the latest report.
    var selectedReportID: String?
    @ObservationIgnored private var reportFetchedAt: Date?
    @ObservationIgnored private var reportRequest = 0
    /// Start of today; changes at midnight so "اليوم" / "أمس" labels get redrawn.
    private(set) var today = Fmt.calendar.startOfDay(for: Date())

    // MARK: Links from the PC

    /// Websites of the cloud apps as the PC sends them (kept, so the tiles still work while the PC is not answering).
    private(set) var appLinks: [String: URL] = [:]
    private(set) var notifyInfo: NotifyInfo?
    private(set) var installedApps: Set<CloudApp> = []
    private(set) var ntfyInstalled = false

    // MARK: Pairing

    private(set) var pairing: PairingState = .idle
    private(set) var pendingPair: PairLink?
    @ObservationIgnored private var afterSettings: AfterSettings?
    private(set) var welcomeNotice: String?
    private(set) var pairSuccessCount = 0
    private(set) var isUnpairing = false

    // MARK: Backup

    private(set) var backupStarting = false
    private(set) var backupMessage: String?
    private(set) var backupStartCount = 0

    // MARK: Alerts

    private(set) var lastSeenEvents: Date?
    private(set) var backgroundAlerts = false
    private(set) var notificationsDenied = false
    /// Background App Refresh is off for this app (or the whole phone), so the backup alerts can't run.
    private(set) var backgroundRefreshBlocked = false

    // MARK: Demo

    @ObservationIgnored private var demoBackupEnds: Date?
    @ObservationIgnored private var demoLastBackup: Date?

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        let demo = arguments.contains("-demo")
        var screen: DemoScreen?
        if let index = arguments.firstIndex(of: "-screen"), arguments.indices.contains(index + 1) {
            screen = DemoScreen(rawValue: arguments[index + 1].lowercased())
        }

        if demo {
            isDemo = true
            demoScreen = screen
            deviceName = DemoData.deviceName
            serverURL = DemoData.server
            lastSeenEvents = Date().addingTimeInterval(-3 * 3600)
            if screen == .events {
                selectedTab = .events
            } else if screen == .report {
                selectedTab = .report
            } else if screen == .settings {
                showSettings = true
            }
            isPaired = screen != .welcome
            if isPaired { loadDemoData() }
        } else {
            deviceName = Prefs.deviceName ?? Self.currentDeviceName()
            token = Keychain.readToken()
            serverURL = Prefs.server
            isPaired = token != nil && serverURL != nil
            lastSeenEvents = Prefs.lastSeenEvents
            backgroundAlerts = Prefs.backgroundAlerts
            appLinks = Prefs.appLinks
            notifyInfo = Prefs.notify
        }
    }

    // MARK: Derived state

    /// The status on screen is fresh: the last request for it worked. False while the PC (or the phone's internet)
    /// is not answering; the last status is then shown as stale, not as live.
    var isLive: Bool { status != nil && statusError == nil }

    var isPairing: Bool { pairing == .working }

    var pairingFailure: String? {
        if case .failed(let message) = pairing { return message }
        return nil
    }

    /// Drives the "تبي تربط الجوال من جديد؟" alert.
    var isConfirmingPair: Bool {
        get { pendingPair != nil }
        set { if !newValue { pendingPair = nil } }
    }

    /// Drives the "ما تم الربط" alert. Only while paired: on the welcome screen the error is shown inline instead.
    var isShowingPairFailure: Bool {
        get { isPaired && pairingFailure != nil }
        set { if !newValue { clearPairingError() } }
    }

    /// The Settings toggle: flips right away, then asks for permission (a refusal turns it back off).
    var backgroundAlertsEnabled: Bool {
        get { backgroundAlerts }
        set {
            backgroundAlerts = newValue
            Task { await setBackgroundAlerts(newValue) }
        }
    }

    /// What the history picker shows as picked: the chosen week, or the latest one.
    var reportSelection: String {
        get { selectedReportID ?? report?.id ?? reportHistory.first?.id ?? "" }
        set { selectedReportID = newValue == reportHistory.first?.id ? nil : newValue }
    }

    /// The "عرض تجريبي" capsule: demo mode, but not while taking screenshots.
    var showsDemoBadge: Bool { isDemo && demoScreen == nil }

    var serverDisplay: String {
        guard let serverURL else { return "—" }
        return serverURL.host ?? serverURL.absoluteString
    }

    /// Problems (bad/warn) newer than the last time the Events tab was opened.
    var unseenAlerts: Int {
        guard let since = lastSeenEvents else { return 0 }
        return events.filter { event in
            guard event.kind.isAlert, let time = event.time else { return false }
            return time > since
        }.count
    }

    /// The app tiles on Home, in order.
    var appTiles: [AppTileInfo] {
        CloudApp.allCases.map { app in
            AppTileInfo(app: app, state: tileState(for: app), installed: installedApps.contains(app), url: webURL(for: app))
        }
    }

    /// The website of a cloud app: what the PC sent, otherwise the built-in address.
    func webURL(for app: CloudApp) -> URL? {
        appLinks[app.rawValue]
    }

    /// ntfy details come from the PC (`notify` in the status); nil until it has answered once.
    var ntfyServer: String? { Self.nonEmpty(notifyInfo?.server) }
    var ntfyUser: String? { Self.nonEmpty(notifyInfo?.user) }
    var ntfyTopic: String? { Self.nonEmpty(notifyInfo?.topic) }

    var header: HeaderState {
        _ = today // "آخر تحديث اليوم …" becomes "أمس …" after midnight even when nothing else changed
        let updated = lastUpdated.map { "آخر تحديث \(Fmt.relative($0))" }
        if let error = statusError {
            // The PC being off or out of reach is a state, not a fault: grey, with what we last knew.
            switch error {
            case .offline:
                return HeaderState(tone: .neutral, title: "الجوال مو متصل بالإنترنت", subtitle: updated, canRetry: true)
            case .unreachable:
                return HeaderState(
                    tone: .neutral,
                    title: "الكمبيوتر ما يرد",
                    subtitle: Self.lines(unreachableHint, updated),
                    canRetry: true
                )
            default:
                return HeaderState(
                    tone: .warning,
                    title: "ما قدرت أجيب الحالة",
                    subtitle: Self.lines(error.message, updated),
                    canRetry: true
                )
            }
        }
        guard let status else {
            return HeaderState(tone: .neutral, title: "يجيب الحالة…", subtitle: nil, loading: true)
        }
        if status.cloudOff {
            return HeaderState(tone: .neutral, title: "السحابة طافية بطلبك", subtitle: "شغّلها من برنامج الكمبيوتر وقت ما تحتاجها")
        }
        let summary = status.summary?.trimmingCharacters(in: .whitespacesAndNewlines)
        let summaryText = (summary?.isEmpty ?? true) ? nil : summary
        if status.healthy ?? (summaryText == "كل شيء شغّال") {
            return HeaderState(tone: .good, title: summaryText ?? "كل شيء شغّال", subtitle: updated)
        }
        let tone: StatusTone = status.engine == false ? .bad : .warning
        return HeaderState(tone: tone, title: summaryText ?? "فيه شي يحتاج نظرة", subtitle: updated)
    }

    /// Why the PC may not be answering, from the last status it sent.
    private var unreachableHint: String {
        if let status {
            if status.cloudOff { return "آخر مرة كانت السحابة طافية بطلبك." }
            if let backup = status.backup, backup.running, backup.phase?.lowercased() == "docker" {
                return "النسخة الليلية توقّف السحابة دقايق، وبترجع لحالها."
            }
            switch status.mode?.lowercased() {
            case "gaming": return "آخر مرة كان الكمبيوتر على وضع الألعاب."
            case "local": return "آخر مرة كان الكمبيوتر على وضع «محلي فقط»."
            default: break
            }
        }
        return "ممكن يكون طافي أو على وضع الألعاب."
    }

    private func tileState(for app: CloudApp) -> TileState {
        guard let status, isLive else { return .unknown }
        if status.cloudOff { return .cloudOff }
        if let backup = status.backup, backup.running, backup.phase?.lowercased() == "docker" { return .backupPause }
        guard let state = status.apps.first(where: { $0.id == app.rawValue }) else { return .unknown }
        return state.isUp ? .up : .down
    }

    // MARK: Refresh

    /// Fetches status and events. Called on launch, every 30 s (4 s while a backup runs) and on pull to refresh.
    /// - Parameter wantEvents: false skips the events (the fast polling during a backup only needs the status).
    func refresh(events wantEvents: Bool = true) async {
        if isDemo {
            if isPaired { loadDemoData() }
            return
        }
        guard isPaired, let client = makeClient() else { return }
        let session = token
        statusRequest += 1
        let request = statusRequest
        defer { rollDay() }

        do {
            let fresh = try await client.status()
            guard request == statusRequest, session == token, isPaired else { return }
            applyStatus(fresh)
        } catch {
            guard request == statusRequest, session == token, isPaired else { return }
            if let issue = classify(error) {
                statusError = issue
                updateBackupRunning()
                // The events come from the same PC: no need to wait for a second timeout.
                if issue.isUnreachable {
                    eventsError = issue
                    eventsLoaded = true
                    return
                }
            }
        }

        guard wantEvents || !eventsLoaded, session == token, isPaired else { return }

        do {
            let list = try await client.events(limit: 60)
            guard session == token, isPaired else { return }
            withAnimation(Self.motion) { events = list }
            eventsError = nil
            eventsLoaded = true
            eventsFetchedAt = Date()
            if lastSeenEvents == nil || selectedTab == .events { markEventsSeen() }
        } catch {
            guard session == token, isPaired else { return }
            if let issue = classify(error) {
                eventsError = issue
                eventsLoaded = true
            }
        }
    }

    /// Loads the picked week (or the latest) unless it is already on screen; the latest is fetched again after an hour
    /// (a new report is made every Friday).
    func loadReportIfNeeded() async {
        if reportLoaded, reportError == nil {
            let wanted = selectedReportID ?? reportHistory.first?.id
            if wanted == nil || report?.id == wanted {
                // An older week never changes.
                if selectedReportID != nil || isDemo { return }
                if let fetched = reportFetchedAt, Date().timeIntervalSince(fetched) < 3600 { return }
            }
        }
        await loadReport(id: selectedReportID)
    }

    func loadReport(id: String?) async {
        if isDemo {
            report = DemoData.report(id: id)
            reportHistory = DemoData.history
            reportError = nil
            reportLoaded = true
            return
        }
        guard isPaired, let client = makeClient() else { return }
        let session = token
        reportRequest += 1
        let request = reportRequest
        reportLoading = true
        reportSwitching = report != nil && (id ?? reportHistory.first?.id) != report?.id
        defer {
            if request == reportRequest {
                reportLoading = false
                reportSwitching = false
            }
        }
        do {
            let response = try await client.report(id: id)
            // A newer request (another week picked) wins.
            guard request == reportRequest, session == token, isPaired else { return }
            report = response.report
            reportHistory = response.history
            reportError = nil
            reportLoaded = true
            reportFetchedAt = Date()
        } catch {
            guard request == reportRequest, session == token, isPaired else { return }
            if let issue = classify(error) {
                reportError = issue
                reportLoaded = true
            }
        }
    }

    // MARK: Backup

    func startBackup() async {
        backupMessage = nil
        if isDemo {
            guard !isBackupRunning else { return }
            demoBackupEnds = Date().addingTimeInterval(14)
            backupStartCount += 1
            announce("بدأ النسخ")
            loadDemoData()
            return
        }
        guard !backupStarting, let client = makeClient() else { return }
        let session = token
        backupStarting = true
        defer { backupStarting = false }
        do {
            let result = try await client.startBackup()
            guard session == token, isPaired else { return }
            if result.started {
                Prefs.manualBackupAt = Date()
                backupStartCount += 1
                announce("بدأ النسخ")
                if var optimistic = status, optimistic.backup != nil {
                    optimistic.backup?.running = true
                    optimistic.backup?.phase = ""
                    withAnimation(Self.motion) { status = optimistic }
                    updateBackupRunning()
                }
                await refresh()
            } else {
                backupMessage = result.message ?? "ما قدرت أبدأ النسخ الحين."
                announce(backupMessage ?? "")
            }
        } catch {
            // A late 401 from a token that was replaced in the meantime must not unpair the new one.
            guard session == token, isPaired else { return }
            if let issue = classify(error) {
                backupMessage = issue.message
                announce(issue.message)
            }
        }
    }

    func clearBackupMessage() {
        backupMessage = nil
    }

    // MARK: Events

    /// Remembers the newest event as seen (clears the tab badge).
    func markEventsSeen() {
        guard let newest = events.compactMap({ $0.time }).max() else { return }
        if let last = lastSeenEvents, last >= newest { return }
        lastSeenEvents = newest
        if !isDemo { Prefs.lastSeenEvents = newest }
    }

    /// From an ntfy/local alert or `fzycloud://events`.
    func openEvents() {
        guard isPaired else { return }
        showSettings = false
        selectedTab = .events
        markEventsSeen()
    }

    // MARK: Deep links and pairing

    func handle(url: URL) {
        guard url.scheme?.lowercased() == "fzycloud" else { return }
        let target = (url.host ?? url.pathComponents.first(where: { $0 != "/" }) ?? "").lowercased()
        switch target {
        case "pair":
            if let link = PairLink(url: url) {
                requestPair(link)
            } else {
                showPairingError("رابط الربط ناقص أو غلط. اضغط «اربط آيفون» في برنامج الكمبيوتر وامسح الرمز الجديد.")
            }
        case "events":
            openEvents()
        default:
            break
        }
    }

    /// Text from the paste button on the welcome screen ("ألصق رابط الربط").
    func pasteLink(_ text: String) {
        guard let link = PairLink(text: text) else {
            showPairingError("اللي نسخته مو رابط ربط. امسح الرمز اللي في برنامج الكمبيوتر بكاميرا الآيفون.")
            return
        }
        requestPair(link)
    }

    /// Pairs right away, or asks first when this phone is already paired.
    func requestPair(_ link: PairLink) {
        guard !isPairing else { return }
        if isPaired && !isDemo {
            if showSettings {
                afterSettings = .confirmPair(link)
                showSettings = false
            } else {
                pendingPair = link
            }
        } else {
            startPairing(link)
        }
    }

    /// Called by the Settings sheet once it has finished closing.
    func settingsDidDismiss() {
        guard let next = afterSettings else { return }
        afterSettings = nil
        switch next {
        case .confirmPair(let link):
            requestPair(link)
        case .failure(let message):
            if !isPairing { pairing = .failed(message) }
        }
    }

    /// "اربط" in the confirmation alert, with the link that alert was shown for.
    func confirmPair(_ link: PairLink) {
        startPairing(link)
    }

    func cancelPendingPair() {
        pendingPair = nil
    }

    func clearPairingError() {
        if case .failed = pairing { pairing = .idle }
    }

    func pair(with link: PairLink) async {
        if isDemo { leaveDemo() }
        pendingPair = nil
        pairing = .working
        let name = deviceName
        // The device this phone replaces; removed on the PC once the new pairing works.
        let previous = makeClient()
        do {
            let result = try await APIClient(baseURL: link.server, token: nil).pair(code: link.code, name: name)
            guard let newToken = result.token?.trimmingCharacters(in: .whitespacesAndNewlines), !newToken.isEmpty else {
                throw APIError.badResponse
            }
            guard Keychain.saveToken(newToken) else {
                pairing = .failed("ما قدرت أكمّل الربط على الجوال. اضغط «اربط آيفون» في برنامج الكمبيوتر مرة ثانية وامسح الرمز الجديد.")
                return
            }
            if let previous, previous.token != newToken {
                Task { _ = try? await previous.unpair() }
            }
            Prefs.server = link.server
            Prefs.deviceId = result.deviceId
            Prefs.deviceName = name
            Prefs.lastSeenEvents = nil
            Prefs.lastErrorText = nil
            Prefs.lastErrorSeen = nil
            Prefs.manualBackupAt = nil

            resetData()
            token = newToken
            serverURL = link.server
            lastSeenEvents = nil
            welcomeNotice = nil
            selectedTab = .home
            pairing = .idle
            isPaired = true
            pairSuccessCount += 1
            await refresh()
        } catch {
            let failure = APIClient.map(error)
            switch failure {
            case .cancelled:
                pairing = .idle
            case .unauthorized(let message):
                pairing = .failed(message ?? "رمز الربط غلط أو انتهى (يشتغل 10 دقايق ومرة وحدة). اضغط «اربط آيفون» في برنامج الكمبيوتر وامسح الرمز الجديد.")
            default:
                pairing = .failed(failure.message)
            }
        }
    }

    /// "افصل هذا الجوال": removes the device on the PC, then forgets the token.
    func unpair() async {
        if isDemo {
            leaveDemo()
            return
        }
        guard !isUnpairing else { return }
        isUnpairing = true
        defer { isUnpairing = false }
        var reachedPC = true
        if let client = makeClient() {
            do {
                try await client.unpair()
            } catch {
                switch APIClient.map(error) {
                case .unauthorized:
                    break // already removed on the PC
                default:
                    reachedPC = false
                }
            }
        }
        forgetPairing(notice: reachedPC ? nil : "انفصل الجوال هنا، بس الكمبيوتر ما رد. افصله من برنامج الكمبيوتر بعدين: الإعدادات ← تطبيق الآيفون ← «افصل».")
    }

    // MARK: Demo

    func enterDemo() {
        isDemo = true
        if demoScreen == .welcome { demoScreen = nil }
        deviceName = DemoData.deviceName
        serverURL = DemoData.server
        pairing = .idle
        welcomeNotice = nil
        selectedTab = .home
        resetData()
        lastSeenEvents = Date().addingTimeInterval(-3 * 3600)
        isPaired = true
        loadDemoData()
    }

    func leaveDemo() {
        isDemo = false
        demoScreen = nil
        demoBackupEnds = nil
        demoLastBackup = nil
        showSettings = false
        selectedTab = .home
        resetData()
        deviceName = Prefs.deviceName ?? Self.currentDeviceName()
        token = Keychain.readToken()
        serverURL = Prefs.server
        lastSeenEvents = Prefs.lastSeenEvents
        backgroundAlerts = Prefs.backgroundAlerts
        appLinks = Prefs.appLinks
        notifyInfo = Prefs.notify
        isPaired = token != nil && serverURL != nil
    }

    // MARK: Background alerts

    func setBackgroundAlerts(_ enabled: Bool) async {
        notificationsDenied = false
        guard enabled else {
            backgroundAlerts = false
            backgroundRefreshBlocked = false
            if !isDemo {
                Prefs.backgroundAlerts = false
                BackgroundRefresh.cancel()
            }
            return
        }
        backgroundAlerts = true
        if isDemo { return }
        let granted = await LocalAlerts.requestPermission()
        guard backgroundAlerts else { return } // switched off again while iOS was asking
        if granted {
            Prefs.backgroundAlerts = true
            Prefs.lastNotified = Date()
            BackgroundRefresh.schedule()
            checkBackgroundRefresh()
        } else {
            backgroundAlerts = false
            Prefs.backgroundAlerts = false
            notificationsDenied = true
        }
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .background:
            if backgroundAlerts && !isDemo && isPaired { BackgroundRefresh.schedule() }
        case .active:
            rollDay()
            refreshInstalledApps()
            checkBackgroundRefresh()
            if !isDemo && isPaired {
                Task { await refreshNotificationState() }
            }
            if selectedTab == .events { markEventsSeen() }
        default:
            break
        }
    }

    /// Notifications can be turned off (or on again) in the iPhone Settings while the app is away: the note under the
    /// toggle shows while the alerts are on but not allowed, and goes away once they are allowed again.
    private func refreshNotificationState() async {
        let denied = await LocalAlerts.isDenied()
        let show = denied && (backgroundAlerts || notificationsDenied)
        if show != notificationsDenied { notificationsDenied = show }
    }

    /// Which cloud apps (and ntfy) are installed; checked again whenever the app comes to the front.
    func refreshInstalledApps() {
        let apps = Set(CloudApp.allCases.filter { AppLauncher.isInstalled($0) })
        if apps != installedApps { installedApps = apps }
        let ntfy = AppLauncher.isNtfyInstalled
        if ntfy != ntfyInstalled { ntfyInstalled = ntfy }
    }

    private func checkBackgroundRefresh() {
        let blocked = backgroundAlerts && !isDemo && UIApplication.shared.backgroundRefreshStatus != .available
        if blocked != backgroundRefreshBlocked { backgroundRefreshBlocked = blocked }
    }

    // MARK: Helpers

    /// No animation for data that changes on its own when Reduce Motion is on.
    private static var motion: Animation? {
        UIAccessibility.isReduceMotionEnabled ? nil : .smooth
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func lines(_ parts: String?...) -> String? {
        let kept = parts.compactMap { $0 }.filter { !$0.isEmpty }
        return kept.isEmpty ? nil : kept.joined(separator: "\n")
    }

    private func makeClient() -> APIClient? {
        guard let serverURL, let token else { return nil }
        return APIClient(baseURL: serverURL, token: token)
    }

    /// Stores a fresh status from the PC.
    private func applyStatus(_ received: CloudStatus) {
        var fresh = received
        hideStaleBackupError(in: &fresh)
        // A refusal ("already running", "drive E not attached") stops being true once that changes.
        if backupMessage != nil, let new = fresh.backup {
            let old = status?.backup
            if new.running != (old?.running ?? false) || (new.attached == true && old?.attached != true) {
                backupMessage = nil
            }
        }
        // VoiceOver hears when a backup starts or moves on to its next step.
        if let new = fresh.backup, new.running, let old = status?.backup, !old.running || old.phase != new.phase {
            announce(Fmt.backupPhase(new.phase))
        }
        withAnimation(Self.motion) { status = fresh }
        statusError = nil
        lastUpdated = Date()
        learnLinks(from: fresh)
        updateBackupRunning()
    }

    /// The PC keeps `backup.lastError` (a failed "انسخ الآن") until the next backup started by hand, even after later
    /// nightly backups worked. It has no time, so remember when this phone first saw it and hide it once a newer
    /// files backup exists. The PC clears `lastError` when a hand-started backup begins, so a failure seen after this
    /// phone's own start can't be older than that start: the start time is used then (the failure may have happened
    /// while the app was closed, before a nightly backup that worked).
    private func hideStaleBackupError(in fresh: inout CloudStatus) {
        guard let backup = fresh.backup else { return }
        let manualStart = Prefs.manualBackupAt
        guard let text = Self.nonEmpty(backup.lastError) else {
            if Prefs.lastErrorText != nil {
                Prefs.lastErrorText = nil
                Prefs.lastErrorSeen = nil
            }
            // The backup this phone started finished fine.
            if let manualStart, !backup.running, let okAt = backup.lastFiles?.at, okAt > manualStart {
                Prefs.manualBackupAt = nil
            }
            return
        }
        var seen = Prefs.lastErrorSeen
        if let manualStart, !backup.running {
            seen = manualStart
            Prefs.lastErrorText = text
            Prefs.lastErrorSeen = manualStart
            Prefs.manualBackupAt = nil
        } else if Prefs.lastErrorText != text || seen == nil {
            let now = Date()
            seen = now
            Prefs.lastErrorText = text
            Prefs.lastErrorSeen = now
        }
        if let seen, let okAt = backup.lastFiles?.at, okAt > seen {
            fresh.backup?.lastError = nil
        }
    }

    private func learnLinks(from fresh: CloudStatus) {
        if let minutes = fresh.utcOffset, minutes != APIDate.offsetMinutes {
            APIDate.offsetMinutes = minutes
        }
        var links = appLinks
        for app in fresh.apps where CloudApp(rawValue: app.id) != nil {
            if let url = app.url { links[app.id] = url }
        }
        if links != appLinks {
            appLinks = links
            Prefs.appLinks = links
        }
        if let notify = fresh.notify, notify != notifyInfo {
            notifyInfo = notify
            Prefs.notify = notify
        }
    }

    private func updateBackupRunning() {
        let running = isLive && (status?.backup?.running ?? false)
        guard running != isBackupRunning else { return }
        // A finished run says how it went. A PC that stopped answering is not a finished run.
        if isBackupRunning, isLive, let backup = status?.backup {
            announce(backup.health(running: false).headline)
        }
        isBackupRunning = running
    }

    /// Says a short update with VoiceOver (nothing happens without it). Posted from the model, so it works on every tab.
    private func announce(_ text: String) {
        guard !text.isEmpty else { return }
        AccessibilityNotification.Announcement(text).post()
    }

    /// Moves "today" at midnight and regroups the events by day.
    private func rollDay() {
        let start = Fmt.calendar.startOfDay(for: Date())
        if start != today { today = start }
        let days = EventDay.group(events)
        if days != eventDays { eventDays = days }
    }

    /// Maps an error; returns nil when there is nothing to show (cancelled, or the device got unpaired).
    private func classify(_ error: Error) -> APIError? {
        let mapped = APIClient.map(error)
        switch mapped {
        case .cancelled:
            return nil
        case .unauthorized:
            forgetPairing(notice: Self.unpairedNotice)
            return nil
        default:
            return mapped
        }
    }

    /// Shows a pairing problem: inline on the welcome screen, as an alert when paired.
    /// With Settings open, the alert waits until the sheet has closed.
    private func showPairingError(_ message: String) {
        guard !isPairing else { return }
        if showSettings {
            afterSettings = .failure(message)
            showSettings = false
        } else {
            pairing = .failed(message)
        }
    }

    /// Marks the pairing as started at once, so a double tap or a link delivered twice can't send the one-time code twice.
    private func startPairing(_ link: PairLink) {
        guard !isPairing else { return }
        pendingPair = nil
        pairing = .working
        Task { await pair(with: link) }
    }

    private func forgetPairing(notice: String?) {
        // A new pairing link may be waiting for "اربط" (usually because the PC removed this phone): use it right away.
        var waiting = pendingPair
        if case .confirmPair(let link)? = afterSettings { waiting = link }
        afterSettings = nil

        Keychain.deleteToken()
        Prefs.server = nil
        Prefs.deviceId = nil
        Prefs.lastSeenEvents = nil
        Prefs.lastNotified = nil
        Prefs.lastErrorText = nil
        Prefs.lastErrorSeen = nil
        Prefs.manualBackupAt = nil
        Prefs.appLinks = [:]
        Prefs.notify = nil
        if backgroundAlerts {
            Prefs.backgroundAlerts = false
            BackgroundRefresh.cancel()
        }
        token = nil
        serverURL = nil
        backgroundAlerts = false
        backgroundRefreshBlocked = false
        lastSeenEvents = nil
        appLinks = [:]
        notifyInfo = nil
        resetData()
        showSettings = false
        pendingPair = nil
        selectedTab = .home
        welcomeNotice = notice
        isPaired = false

        if let waiting {
            welcomeNotice = nil
            startPairing(waiting)
        }
    }

    private func resetData() {
        status = nil
        statusError = nil
        lastUpdated = nil
        events = []
        eventDays = []
        eventsError = nil
        eventsLoaded = false
        eventsFetchedAt = nil
        report = nil
        reportHistory = []
        reportError = nil
        reportLoaded = false
        reportFetchedAt = nil
        selectedReportID = nil
        backupMessage = nil
        updateBackupRunning()
    }

    private func loadDemoData() {
        let now = Date()
        if let ends = demoBackupEnds, ends <= now {
            demoBackupEnds = nil
            demoLastBackup = ends
        }
        let running = demoScreen == .backup || demoBackupEnds != nil
        var demo = DemoData.status(running: running, lastBackup: demoLastBackup)
        if demoScreen == .cloudoff { demo.cloudOff = true }
        if demoScreen == .problems { demo = DemoData.withProblems(demo) }
        withAnimation(Self.motion) {
            status = demo
        }
        appLinks = DemoData.links          // in memory only: demo mode never saves anything
        notifyInfo = DemoData.notify
        // "offline": the PC stopped answering 25 minutes ago; its last status stays on screen.
        statusError = demoScreen == .offline ? APIError.unreachable : nil
        eventsError = demoScreen == .offline ? APIError.unreachable : nil
        lastUpdated = demoScreen == .offline ? now.addingTimeInterval(-25 * 60) : now
        updateBackupRunning()
        if events.isEmpty { events = DemoData.events() }
        eventsLoaded = true
        if report == nil {
            report = DemoData.report(id: nil)
            reportHistory = DemoData.history
        }
        reportLoaded = true
        rollDay()
        if selectedTab == .events { markEventsSeen() }
    }

    private static func currentDeviceName() -> String {
        let name = UIDevice.current.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "iPhone" : String(name.prefix(40))
    }
}
