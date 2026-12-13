import Foundation
import Observation
import SwiftUI
import UIKit
import WidgetKit

enum AppTab: Hashable {
    case home, events, report
}

/// `-screen <name>` for simulator screenshots. Besides the healthy screens: offline = Home with the PC not answering
/// (the last status kept), cloudoff = the cloud turned off, appoff = the PC program closed (its guard answers), problems = an app down, drive E unplugged and a failed backup.
/// apps = the "كل التطبيقات" sheet, appdetail = the photos app's sheet (an update with notes), mode = the mode switcher.
/// backup = the backup screen while a backup runs, backupdone = the same screen with nothing running,
/// running = Home while a backup runs.
/// The backup screen scrolled to its schedule clock: clock = the usual night (the two times a few minutes apart),
/// clockclose = both at the same minute, clocknonext = no next run, clocknolast = no backup yet.
enum DemoScreen: String {
    case welcome, home, backup, backupdone, running, events, report, settings, offline, cloudoff, appoff, problems, apps, appdetail, mode, layout
    case clock, clockclose, clocknonext, clocknolast

    /// The backup screen, opened at its schedule.
    var showsClock: Bool {
        self == .clock || self == .clockclose || self == .clocknonext || self == .clocknolast
    }
}

/// A sheet over Home.
enum HomeSheet: Identifiable, Equatable {
    case apps
    case app(AppRef)
    case mode
    /// The backup screen, opened from the backup card.
    case backup

    var id: String {
        switch self {
        case .apps: return "apps"
        case .app(let ref): return "app-" + ref.id
        case .mode: return "mode"
        case .backup: return "backup"
        }
    }
}

/// Which app a detail sheet is about: a Home tile (known before `/v1/apps` has answered) or a project from the list.
struct AppRef: Hashable, Identifiable {
    var cloudApp: CloudApp?
    var project: String?

    var id: String { project ?? cloudApp?.rawValue ?? "" }
}

enum AppActionKind: Equatable {
    case update, restart
}

/// A message under an app's actions, the mode switcher or the photo processing switch.
struct ControlNotice: Equatable {
    var tone: StatusTone
    var text: String
    /// The update was refused because the database backup is old: offer "انسخ الآن" and "حدّث على أي حال".
    var needsBackup = false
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

    // MARK: Remote control

    var homeSheet: HomeSheet?
    /// Every app the PC runs (`/v1/apps`), loaded when a tile, the list or Siri needs it.
    private(set) var managedApps: [ManagedApp] = []
    private(set) var appsLoaded = false
    private(set) var appsError: APIError?
    /// The PC is looking for updates (about a minute).
    private(set) var appsChecking = false
    private(set) var appsCheckedAt: Date?
    /// A refusal from "افحص التحديثات".
    private(set) var appsNotice: String?
    /// Projects with an update or restart request on its way (or waiting for Face ID), and which one.
    private(set) var appRequests: [String: AppActionKind] = [:]
    /// Projects whose update or restart finished while this app was watching (so "تم" is news, not history).
    private(set) var finishedHere: Set<String> = []
    /// What the last request on an app said (project → message). The PC's own `op` covers the rest.
    private(set) var appNotices: [String: ControlNotice] = [:]
    /// The mode being switched to (Face ID, then the request).
    private(set) var modeSwitching: PCMode?
    private(set) var modeNotice: ControlNotice?
    /// The mode just switched to, shown until the PC's status agrees (see `applyStatus`).
    @ObservationIgnored private var modeHeld: (mode: PCMode, until: Date)?
    /// The photo processing switch's new position while Face ID and the request run.
    private(set) var photosPending: Bool?
    private(set) var photosNotice: ControlNotice?
    /// "شغّل السحابة": Face ID and the request are running.
    private(set) var cloudStarting = false
    /// What starting the cloud ended with (kept on Home a few seconds after the cloud is back).
    private(set) var cloudNotice: ControlNotice?
    @ObservationIgnored private var cloudPoll: Task<Void, Never>?
    /// "شغّل البرنامج": Face ID and the request are running.
    private(set) var appStarting = false
    /// What opening the PC program ended with (kept on Home a few seconds after it is back).
    private(set) var appNotice: ControlNotice?
    @ObservationIgnored private var appPoll: Task<Void, Never>?
    /// Haptics: something the owner asked for went through / was refused.
    private(set) var controlSuccessCount = 0
    private(set) var controlWarningCount = 0
    @ObservationIgnored private var appsPoll: Task<Void, Never>?
    @ObservationIgnored private var appsPollID = 0
    @ObservationIgnored private var appsRequest = 0
    /// Keep polling at least until then: right after a request the PC may not report the work as busy yet.
    @ObservationIgnored private var pollAtLeastUntil = Date.distantPast

    // MARK: Widget

    @ObservationIgnored private var lastSnapshot: CloudSnapshot?
    @ObservationIgnored private var lastSnapshotWrite: Date?
    /// The request for the widget's own key, while it runs.
    @ObservationIgnored private var widgetKeyTask: Task<Void, Never>?
    @ObservationIgnored private var widgetKeyTriedAt: Date?

    // MARK: Demo

    @ObservationIgnored private var demoBackupEnds: Date?
    @ObservationIgnored private var demoLastBackup: Date?
    @ObservationIgnored private var demoMode: PCMode = .normal
    @ObservationIgnored private var demoPhotosPaused = false
    @ObservationIgnored private var demoCloudStarted = false
    @ObservationIgnored private var demoAppStarted = false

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
            } else if screen == .settings || screen == .layout {
                showSettings = true
            } else if screen == .apps {
                homeSheet = .apps
            } else if screen == .appdetail {
                homeSheet = .app(AppRef(cloudApp: .photos, project: nil))
            } else if screen == .mode {
                homeSheet = .mode
            } else if screen == .backup || screen == .backupdone || screen?.showsClock == true {
                homeSheet = .backup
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
            if !isPaired { clearWidget() }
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

    /// The home screen's sections in his order, and the ones he hid (kept on this phone).
    var homeOrder: [HomeSection] = HomeSection.order(from: Prefs.homeOrder) {
        didSet { Prefs.homeOrder = homeOrder.map(\.rawValue) }
    }

    var homeHidden: Set<HomeSection> = Set(Prefs.homeHidden.compactMap(HomeSection.init(rawValue:))) {
        didSet { Prefs.homeHidden = HomeSection.standard.filter(homeHidden.contains).map(\.rawValue) }
    }

    /// The sections the home screen shows, in order.
    var homeSections: [HomeSection] { homeOrder.filter { !homeHidden.contains($0) } }

    func moveHomeSections(from source: IndexSet, to destination: Int) {
        homeOrder.move(fromOffsets: source, toOffset: destination)
    }

    func setHomeSection(_ section: HomeSection, shown: Bool) {
        if shown { homeHidden.remove(section) } else { homeHidden.insert(section) }
    }

    func resetHomeLayout() {
        homeOrder = HomeSection.standard
        homeHidden = []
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

    /// The tone and the big sentence come from `StatusHeadline` (shared with the widget); the lines under it are the app's.
    var header: HeaderState {
        _ = today // "آخر تحديث اليوم …" becomes "أمس …" after midnight even when nothing else changed
        let updated = lastUpdated.map { "آخر تحديث \(Fmt.relative($0))" }
        guard let headline = StatusHeadline.make(status: status, problem: statusError.map(Self.problem(for:))) else {
            return HeaderState(tone: .neutral, title: "يجيب الحالة…", subtitle: nil, loading: true)
        }
        let tone = Self.tone(headline.tone)
        if let error = statusError {
            let subtitle: String?
            switch error {
            case .offline: subtitle = updated
            case .unreachable: subtitle = Self.lines(unreachableHint, updated)
            case .appDown(let starting):
                subtitle = Self.lines(starting || appBusy ? "يفتح البرنامج الحين…" : "الكمبيوتر يسمعك. تقدر تشغّل البرنامج من هنا.", updated)
            default: subtitle = Self.lines(error.message, updated)
            }
            return HeaderState(tone: tone, title: headline.title, subtitle: subtitle, canRetry: true)
        }
        if status?.cloudOff == true {
            return HeaderState(tone: tone, title: headline.title, subtitle: "تقدر تشغّلها من هنا وقت ما تحتاجها")
        }
        return HeaderState(tone: tone, title: headline.title, subtitle: updated)
    }

    private static func problem(for error: APIError) -> StatusProblem {
        switch error {
        case .offline: return .offline
        case .unreachable: return .unreachable
        case .appDown: return .appDown
        default: return .other
        }
    }

    private static func tone(_ tone: CloudSnapshot.Tone) -> StatusTone {
        switch tone {
        case .good: return .good
        case .warning: return .warning
        case .bad: return .bad
        case .neutral: return .neutral
        }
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
            ensureWidgetKey()
        } catch {
            guard request == statusRequest, session == token, isPaired else { return }
            if let issue = classify(error) {
                statusError = issue
                updateBackupRunning()
                publishSnapshot()
                // The events come from the same PC: no need to wait for a second timeout.
                if issue.isUnreachable || issue.isAppDown {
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
        guard await authorize("تأكيد بدء النسخ الاحتياطي"), session == token, isPaired else { return }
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
        homeSheet = nil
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
        case "home":
            // The widget: the app opens on Home.
            guard isPaired else { return }
            showSettings = false
            selectedTab = .home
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
            // The widget's key belonged to the device this pairing replaces: a new one is asked for after the first status.
            WidgetAuth.delete()
            widgetKeyTriedAt = nil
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
        demoMode = .normal
        demoPhotosPaused = false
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
        demoMode = .normal
        demoPhotosPaused = false
        homeSheet = nil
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

    // MARK: Remote control

    var currentMode: PCMode? { PCMode(raw: status?.mode) }

    /// The photo processing switch: the new position while it is being confirmed, then what the PC says.
    var photosPausedShown: Bool { photosPending ?? status?.photosPaused ?? false }

    /// Apps with an update ready: from the list once it has loaded, otherwise the status's count.
    var updatesCount: Int {
        appsLoaded && appsError == nil ? managedApps.filter(\.update).count : (status?.updates ?? 0)
    }

    /// Why the remote controls can't be used right now (nil = they can).
    var controlBlockedReason: String? {
        guard let error = statusError else { return nil }
        switch error {
        case .offline: return "الجوال مو متصل بالإنترنت، تقدر تتحكم أول ما يرجع."
        case .unreachable: return "الكمبيوتر ما يرد الحين، تقدر تتحكم أول ما يرجع."
        case .appDown: return "برنامج الكمبيوتر طافي. شغّله من فوق، وبعدها تقدر تتحكم."
        default: return "ما قدرت أوصل للكمبيوتر الحين، جرّب بعد شوي."
        }
    }

    func managedApp(for ref: AppRef) -> ManagedApp? {
        if let project = ref.project {
            return managedApps.first { $0.project == project }
        }
        if let cloudApp = ref.cloudApp {
            return managedApps.first { $0.cloudApp == cloudApp }
        }
        return nil
    }

    /// Fetches `/v1/apps`. Keeps polling every 2.5 s while an update, a restart or a check is running.
    func loadApps() async {
        if isDemo {
            loadDemoApps()
            return
        }
        guard isPaired, let client = makeClient() else { return }
        let session = token
        appsRequest += 1
        let request = appsRequest
        do {
            let response = try await client.apps()
            guard request == appsRequest, session == token, isPaired else { return }
            applyApps(response)
        } catch {
            guard request == appsRequest, session == token, isPaired else { return }
            if let issue = classify(error) {
                appsError = issue
                appsLoaded = true
            }
        }
    }

    /// "افحص التحديثات". Reads only, so no Face ID.
    func checkUpdates() async {
        guard !appsChecking else { return }
        appsNotice = nil
        if isDemo {
            withAnimation(Self.motion) { appsChecking = true }
            try? await Task.sleep(for: .seconds(3))
            guard isDemo else { return }
            withAnimation(Self.motion) { appsChecking = false }
            appsCheckedAt = Date()
            announce("خلص فحص التحديثات")
            return
        }
        guard let client = makeClient() else { return }
        let session = token
        withAnimation(Self.motion) { appsChecking = true }
        do {
            _ = try await client.checkUpdates()
            guard session == token, isPaired else { return }
            announce("بدأ فحص التحديثات")
            pollAtLeastUntil = Date().addingTimeInterval(10)
            startAppsPolling()
        } catch {
            guard session == token, isPaired else { return }
            appsChecking = false
            if let issue = classify(error) {
                appsNotice = issue.message
                controlWarningCount += 1
                announce(issue.message)
            }
        }
    }

    /// "حدّث": Face ID, then `POST /v1/apps/update`. `force` = "حدّث على أي حال" after the old-backup warning.
    func updateApp(_ project: String, force: Bool = false) async {
        await runAppAction(project, update: true, force: force)
    }

    /// "أعد التشغيل": Face ID, then `POST /v1/apps/restart`.
    func restartApp(_ project: String) async {
        await runAppAction(project, update: false, force: false)
    }

    /// "انسخ الآن" from an update that was refused because the database backup is old.
    func backUpBeforeUpdate(_ project: String) async {
        let started = backupStartCount
        await startBackup()
        if backupStartCount > started {
            appNotices[project] = ControlNotice(
                tone: .neutral,
                text: "بدأ النسخ. حدّث بعد ما يخلص، تشوف تقدّمه في الرئيسية."
            )
        } else if let message = backupMessage {
            appNotices[project] = ControlNotice(tone: .bad, text: message, needsBackup: true)
        }
    }

    func clearAppNotice(_ project: String) {
        appNotices[project] = nil
    }

    /// Face ID, then `POST /v1/mode`. The phone's own connection stays up in every mode.
    func setMode(_ mode: PCMode) async {
        guard modeSwitching == nil, mode != currentMode else { return }
        modeNotice = nil
        modeSwitching = mode
        defer { modeSwitching = nil }
        let session = token
        guard await authorize("تأكيد تغيير وضع الكمبيوتر"), session == token, isPaired else { return }

        if isDemo {
            try? await Task.sleep(for: .milliseconds(700))
            guard isDemo else { return }
            demoMode = mode
            withAnimation(Self.motion) { status?.mode = mode.rawValue }
            modeNotice = ControlNotice(tone: .good, text: mode.sentence)
            controlSuccessCount += 1
            announce(mode.sentence)
            return
        }
        guard let client = makeClient() else { return }
        do {
            let result = try await client.setMode(mode)
            guard session == token, isPaired else { return }
            if !result.ok && result.mode == nil {
                let text = result.message ?? "ما تغيّر الوضع. جرّب مرة ثانية."
                modeNotice = ControlNotice(tone: .bad, text: text)
                controlWarningCount += 1
                announce(text)
                return
            }
            let applied = PCMode(raw: result.mode) ?? mode
            modeHeld = (applied, Date().addingTimeInterval(120))
            withAnimation(Self.motion) { status?.mode = applied.rawValue }
            let text = Self.nonEmpty(result.message) ?? applied.sentence
            modeNotice = ControlNotice(tone: .good, text: text)
            controlSuccessCount += 1
            announce(text)
            publishSnapshot()
            await refresh(events: false)
        } catch {
            guard session == token, isPaired else { return }
            if let issue = classify(error) {
                modeNotice = ControlNotice(tone: .bad, text: issue.message)
                controlWarningCount += 1
                announce(issue.message)
            }
        }
    }

    // MARK: Program on

    /// The PC answers through its guard, but the Fzy Cloud program is closed: Home shows the "شغّل البرنامج" card.
    var appPowerShown: Bool {
        appNotice != nil || appStarting || appPoll != nil || statusError?.isAppDown == true
    }

    /// Opening is under way: the phone's request, then waiting for the program to answer.
    var appBusy: Bool {
        if appStarting || appPoll != nil { return true }
        if case .appDown(let starting) = statusError { return starting }
        return false
    }

    /// Face ID, then `POST /v1/app/start`. The guard on the PC answers this while the program is closed,
    /// opens it, and Home re-reads the status until the program answers.
    func startApp() async {
        guard !appBusy else { return }
        appNotice = nil
        appStarting = true
        defer { appStarting = false }
        let session = token
        guard await authorize("تأكيد تشغيل برنامج الكمبيوتر"), session == token, isPaired else { return }

        if isDemo {
            try? await Task.sleep(for: .milliseconds(1500))
            guard isDemo else { return }
            demoAppStarted = true
            loadDemoData()
            finishAppStart(ok: true)
            return
        }
        guard let client = makeClient() else { return }
        do {
            let result = try await client.startApp()
            guard session == token, isPaired else { return }
            guard result.started else {
                // 409: it is running already. Just read the status again.
                await refresh()
                if isLive { finishAppStart(ok: true) } else {
                    let text = Self.nonEmpty(result.message) ?? "ما قدرت أشغّل البرنامج. جرّب مرة ثانية."
                    appNotice = ControlNotice(tone: .bad, text: text)
                    controlWarningCount += 1
                    announce(text)
                }
                return
            }
            announce(Self.nonEmpty(result.message) ?? "يشغّل البرنامج…")
            watchAppStart()
        } catch {
            guard session == token, isPaired else { return }
            if let issue = classify(error) {
                appNotice = ControlNotice(tone: .bad, text: issue.message)
                controlWarningCount += 1
                announce(issue.message)
            }
        }
    }

    /// Re-reads the status every 3 seconds until the program answers (at most 2 minutes).
    private func watchAppStart() {
        appPoll?.cancel()
        let session = token
        appPoll = Task { [weak self] in
            let end = Date().addingTimeInterval(120)
            while !Task.isCancelled, Date() < end {
                try? await Task.sleep(for: .seconds(3))
                guard let self, !Task.isCancelled, session == self.token else { return }
                await self.refresh(events: false)
                if self.isLive { break }
            }
            guard let self, !Task.isCancelled, session == self.token else { return }
            self.appPoll = nil
            self.finishAppStart(ok: self.isLive)
            if self.isLive { await self.refresh() }
        }
    }

    private func finishAppStart(ok: Bool) {
        let text = ok ? "رجع برنامج الكمبيوتر، وتقدر تتحكم من جديد." : "البرنامج ما رد للحين. شوف الكمبيوتر بعد شوي."
        let notice = ControlNotice(tone: ok ? .good : .bad, text: text)
        withAnimation(Self.motion) { appNotice = notice }
        if ok { controlSuccessCount += 1 } else { controlWarningCount += 1 }
        announce(text)
        guard ok else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard let self, self.appNotice == notice else { return }
            withAnimation(Self.motion) { self.appNotice = nil }
        }
    }

    // MARK: Cloud on

    /// The PC answers but its cloud (Docker) is off or being started: Home shows the "شغّل السحابة" card.
    var cloudPowerShown: Bool {
        if cloudNotice != nil || cloudStarting { return true }
        guard let status, isLive else { return false }
        return status.cloudOff || status.engine == false || status.cloudOp?.busy == true
    }

    /// Starting is under way: the phone's request, or the PC's own progress.
    var cloudBusy: Bool {
        cloudStarting || cloudPoll != nil || (isLive && status?.cloudOp?.busy == true)
    }

    /// The PC's progress line while the cloud starts.
    var cloudProgress: String? {
        guard isLive, let op = status?.cloudOp, op.busy else { return nil }
        return Self.nonEmpty(op.text)
    }

    /// Face ID, then `POST /v1/cloud {"action":"start"}`. The PC program and its own tunnel run without Docker,
    /// so this works while the whole cloud is off. Then Home follows the PC's progress until it's done.
    func startCloud() async {
        guard !cloudBusy else { return }
        cloudNotice = nil
        cloudStarting = true
        defer { cloudStarting = false }
        let session = token
        guard await authorize("تأكيد تشغيل السحابة"), session == token, isPaired else { return }

        if isDemo {
            try? await Task.sleep(for: .milliseconds(1200))
            guard isDemo else { return }
            demoCloudStarted = true
            loadDemoData()
            finishCloudStart(CloudOp(busy: false, text: "رجعت السحابة، وكل البرامج ترد.", result: "ok"))
            return
        }
        guard let client = makeClient() else { return }
        do {
            let result = try await client.cloud("start")
            guard session == token, isPaired else { return }
            guard result.started else {
                let text = Self.nonEmpty(result.message) ?? "ما قدرت أشغّل السحابة. جرّب مرة ثانية."
                cloudNotice = ControlNotice(tone: .bad, text: text)
                controlWarningCount += 1
                announce(text)
                return
            }
            let text = Self.nonEmpty(result.message) ?? "يشغّل السحابة…"
            withAnimation(Self.motion) { status?.cloudOp = CloudOp(busy: true, text: text) }
            announce(text)
            watchCloudStart()
        } catch {
            guard session == token, isPaired else { return }
            if let issue = classify(error) {
                cloudNotice = ControlNotice(tone: .bad, text: issue.message)
                controlWarningCount += 1
                announce(issue.message)
            }
        }
    }

    /// Re-reads the status every few seconds until the PC says starting is over (at most 7 minutes).
    private func watchCloudStart() {
        cloudPoll?.cancel()
        let session = token
        cloudPoll = Task { [weak self] in
            let end = Date().addingTimeInterval(420)
            while !Task.isCancelled, Date() < end {
                try? await Task.sleep(for: .seconds(4))
                guard let self, !Task.isCancelled, session == self.token else { return }
                await self.refresh(events: false)
                if let op = self.status?.cloudOp, !op.busy, self.isLive { break }
            }
            guard let self, !Task.isCancelled, session == self.token else { return }
            self.cloudPoll = nil
            if let op = self.status?.cloudOp, !op.busy {
                self.finishCloudStart(op)
            } else {
                self.finishCloudStart(CloudOp(busy: false, text: "السحابة للحين تشتغل. شوف حالتها بعد شوي.", result: "bad"))
            }
            await self.refresh()
        }
    }

    private func finishCloudStart(_ op: CloudOp) {
        let ok = op.result != "bad"
        let text = Self.nonEmpty(op.text) ?? (ok ? "رجعت السحابة." : "ما اكتمل تشغيل السحابة.")
        let notice = ControlNotice(tone: ok ? .good : .bad, text: text)
        withAnimation(Self.motion) { cloudNotice = notice }
        if ok { controlSuccessCount += 1 } else { controlWarningCount += 1 }
        announce(text)
        guard ok else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard let self, self.cloudNotice == notice else { return }
            withAnimation(Self.motion) { self.cloudNotice = nil }
        }
    }

    /// The photo processing switch: Face ID, then `POST /v1/photos/pause`. A refusal puts the switch back.
    func setPhotosPaused(_ paused: Bool) async {
        guard photosPending == nil else { return }
        photosNotice = nil
        photosPending = paused
        defer { photosPending = nil }
        let session = token
        let reason = paused ? "تأكيد إيقاف معالجة الصور" : "تأكيد تشغيل معالجة الصور"
        guard await authorize(reason), session == token, isPaired else { return }
        let done = paused ? "وقفت معالجة الصور" : "رجعت معالجة الصور تشتغل"

        if isDemo {
            try? await Task.sleep(for: .milliseconds(500))
            guard isDemo else { return }
            demoPhotosPaused = paused
            status?.photosPaused = paused
            controlSuccessCount += 1
            announce(done)
            return
        }
        guard let client = makeClient() else { return }
        do {
            let result = try await client.setPhotosPaused(paused)
            guard session == token, isPaired else { return }
            if !result.ok && result.paused == nil {
                let text = result.message ?? "ما قدرت أغيّر معالجة الصور. جرّب مرة ثانية."
                photosNotice = ControlNotice(tone: .bad, text: text)
                controlWarningCount += 1
                announce(text)
                return
            }
            status?.photosPaused = result.paused ?? paused
            controlSuccessCount += 1
            announce(done)
            publishSnapshot()
        } catch {
            guard session == token, isPaired else { return }
            if let issue = classify(error) {
                photosNotice = ControlNotice(tone: .bad, text: issue.message)
                controlWarningCount += 1
                announce(issue.message)
            }
        }
    }

    private func runAppAction(_ project: String, update: Bool, force: Bool) async {
        guard appRequests[project] == nil,
              let app = managedApps.first(where: { $0.project == project }),
              !app.isBusy else { return }
        appRequests[project] = update ? .update : .restart
        defer { appRequests[project] = nil }
        finishedHere.remove(project)
        appNotices[project] = nil
        let session = token
        let name = app.displayName
        let reason = update ? "تأكيد تحديث \(name)" : "تأكيد إعادة تشغيل \(name)"
        guard await authorize(reason), session == token, isPaired else { return }

        if isDemo {
            runDemoAction(project, update: update)
            return
        }
        guard let client = makeClient() else { return }
        do {
            let result: AppActionResult
            if update {
                result = try await client.updateApp(project: project, force: force)
            } else {
                result = try await client.restartApp(project: project)
            }
            guard session == token, isPaired else { return }
            if result.started {
                let text = Self.nonEmpty(result.message) ?? (update ? "بدأ التحديث…" : "يعيد التشغيل…")
                markBusy(project, text: text)
                controlSuccessCount += 1
                announce(update ? "بدأ تحديث \(name)" : "بدأت إعادة تشغيل \(name)")
                pollAtLeastUntil = Date().addingTimeInterval(12)
                startAppsPolling()
            } else {
                let needsBackup = result.result == .needsBackup
                let fallback = update ? "ما قدرت أبدأ التحديث الحين." : "ما قدرت أعيد تشغيله الحين."
                let text = Self.nonEmpty(result.message) ?? fallback
                appNotices[project] = ControlNotice(tone: needsBackup ? .warning : .bad, text: text, needsBackup: needsBackup)
                controlWarningCount += 1
                announce(text)
            }
        } catch {
            guard session == token, isPaired else { return }
            if let issue = classify(error) {
                appNotices[project] = ControlNotice(tone: .bad, text: issue.message)
                controlWarningCount += 1
                announce(issue.message)
            }
        }
    }

    /// Shows the work as started right away; the next poll brings the PC's own words.
    private func markBusy(_ project: String, text: String) {
        guard let index = managedApps.firstIndex(where: { $0.project == project }) else { return }
        withAnimation(Self.motion) {
            managedApps[index].op = AppOperation(busy: true, text: text, result: nil)
        }
    }

    private func applyApps(_ response: AppsResponse) {
        // Work that just finished says how it went.
        for app in response.apps {
            if let old = managedApps.first(where: { $0.project == app.project }), old.isBusy, !app.isBusy {
                reportFinished(app)
            }
        }
        let wasChecking = appsChecking
        // Right after "افحص التحديثات" the PC may not say `checking` yet.
        let checking = response.checking || (wasChecking && Date() < pollAtLeastUntil)
        withAnimation(Self.motion) {
            managedApps = response.apps
            appsChecking = checking
        }
        if wasChecking && !checking {
            let count = response.apps.filter(\.update).count
            announce(count == 0 ? "خلص الفحص، ما فيه تحديثات" : "خلص الفحص")
        }
        appsCheckedAt = response.checkedAt
        appsError = nil
        appsLoaded = true
        if appsNeedPolling { startAppsPolling() }
    }

    private func reportFinished(_ app: ManagedApp) {
        guard let op = app.op, let result = op.result else { return }
        finishedHere.insert(app.project)
        let text = Self.nonEmpty(op.text)
        switch result {
        case .ok:
            controlSuccessCount += 1
            announce(text ?? "خلصت العملية على \(app.displayName)")
        case .bad:
            controlWarningCount += 1
            announce(text ?? "ما نجحت العملية على \(app.displayName)")
        case .needsBackup:
            controlWarningCount += 1
            announce(text ?? "نسخة قواعد البيانات قديمة")
        }
    }

    private var appsNeedPolling: Bool {
        appsChecking || managedApps.contains(where: { $0.isBusy }) || Date() < pollAtLeastUntil
    }

    private func startAppsPolling() {
        guard appsPoll == nil, !isDemo, isPaired else { return }
        appsPollID += 1
        let id = appsPollID
        appsPoll = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(2500))
                if Task.isCancelled { break }
                await loadApps()
                if !appsNeedPolling { break }
            }
            if appsPollID == id { appsPoll = nil }
        }
    }

    private func stopAppsPolling() {
        appsPoll?.cancel()
        appsPoll = nil
    }

    /// Face ID or the passcode before a change. Demo mode changes nothing real, so it doesn't ask.
    private func authorize(_ reason: String) async -> Bool {
        if isDemo { return true }
        return await OwnerCheck.confirm(reason)
    }

    private func loadDemoApps() {
        guard !appsLoaded else { return }
        managedApps = DemoData.apps()
        appsCheckedAt = Date().addingTimeInterval(-3 * 3600)
        appsError = nil
        appsLoaded = true
    }

    /// Demo mode: an update or restart that takes a few seconds and works.
    private func runDemoAction(_ project: String, update: Bool) {
        markBusy(project, text: update ? "ينزّل النسخة الجديدة…" : "يعيد التشغيل…")
        announce(update ? "بدأ التحديث" : "بدأت إعادة التشغيل")
        Task {
            try? await Task.sleep(for: .seconds(update ? 6 : 3))
            guard isDemo, let index = managedApps.firstIndex(where: { $0.project == project }) else { return }
            var app = managedApps[index]
            app.op = AppOperation(busy: false, text: update ? "تم التحديث" : "رجع اشتغل", result: .ok)
            app.state = .running
            if update {
                app.version = app.latestTag ?? app.version
                app.update = false
                app.containers = app.containers.map { container in
                    var copy = container
                    copy.update = false
                    return copy
                }
            }
            withAnimation(Self.motion) { managedApps[index] = app }
            reportFinished(app)
        }
    }

    // MARK: Widget

    /// Saves what the Home-screen widget shows, and asks it to redraw when that changed. Demo mode writes nothing.
    /// - Parameter force: write and redraw even when nothing changed (the background refresh, so the age moves on).
    private func publishSnapshot(force: Bool = false) {
        guard !isDemo else { return }
        guard isPaired else {
            clearWidget()
            return
        }
        let snapshot: CloudSnapshot
        if status == nil, statusError != nil, var saved = CloudSnapshot.read(), saved.paired {
            // No answer yet since launch: keep what the widget last showed, marked not live (as the widget itself does).
            saved.live = false
            snapshot = saved
        } else {
            // Nothing to say before the first answer (or failure).
            guard var made = CloudSnapshot.make(
                status: status,
                problem: statusError.map(Self.problem(for:)),
                updatedAt: lastUpdated
            ) else { return }
            made.backupErrorText = Prefs.lastErrorText
            made.backupErrorSeen = Prefs.lastErrorSeen
            snapshot = made
        }
        let changed = !snapshot.sameContent(as: lastSnapshot)
        let old = lastSnapshotWrite.map { Date().timeIntervalSince($0) > 600 } ?? true
        guard changed || old || force else { return }
        guard CloudSnapshot.write(snapshot) else { return }
        lastSnapshot = snapshot
        lastSnapshotWrite = Date()
        if changed || force {
            WidgetCenter.shared.reloadTimelines(ofKind: CloudSnapshot.widgetKind)
        }
    }

    /// Not paired: removes both of the widget's files (it then asks to open the app) and redraws it if anything was there.
    private func clearWidget() {
        widgetKeyTask?.cancel()
        widgetKeyTask = nil
        widgetKeyTriedAt = nil
        lastSnapshot = nil
        lastSnapshotWrite = nil
        let hadSnapshot = CloudSnapshot.delete()
        let hadKey = WidgetAuth.delete()
        if hadSnapshot || hadKey {
            WidgetCenter.shared.reloadTimelines(ofKind: CloudSnapshot.widgetKind)
        }
    }

    /// Gives the widget its own read-only key so it can fetch the status while the app is closed. Asked for once when
    /// there is none (or it belongs to another PC, or the PC refused it to the widget); a failed request waits 10 minutes.
    private func ensureWidgetKey() {
        guard !isDemo, isPaired, widgetKeyTask == nil, let serverURL, let token else { return }
        let server = serverURL.absoluteString
        if let auth = WidgetAuth.read(), auth.server == server, auth.rejected != true { return }
        if let tried = widgetKeyTriedAt, Date().timeIntervalSince(tried) < 600 { return }
        guard CloudSnapshot.containerURL != nil else { return } // no App Group: nowhere to keep it
        widgetKeyTriedAt = Date()
        let client = APIClient(baseURL: serverURL, token: token)
        widgetKeyTask = Task { [weak self] in
            let key = try? await client.widgetToken()
            // Cancelled = unpaired meanwhile: `clearWidget` already let go of this task.
            guard let self, !Task.isCancelled else { return }
            self.widgetKeyTask = nil
            guard let key, !self.isDemo, self.isPaired,
                  self.token == token, self.serverURL?.absoluteString == server else { return }
            // Only the read-only key goes into the shared container, never the phone's own token.
            guard key != token, !key.hasPrefix("fzy_") else { return }
            if WidgetAuth.write(WidgetAuth(server: server, token: key)) {
                WidgetCenter.shared.reloadTimelines(ofKind: CloudSnapshot.widgetKind)
            }
        }
    }

    /// The background refresh (iOS runs it when it likes): a fresh status for the widget, saved and redrawn even when
    /// nothing changed so its "آخر تحديث" moves on, and the widget's key if it still needs one.
    func refreshInBackground() async {
        guard !isDemo, isPaired else { return }
        await refresh(events: false)
        guard isPaired else { return }
        if status != nil { publishSnapshot(force: true) }
        if let pending = widgetKeyTask { await pending.value }
    }

    // MARK: Background alerts

    func setBackgroundAlerts(_ enabled: Bool) async {
        notificationsDenied = false
        guard enabled else {
            backgroundAlerts = false
            backgroundRefreshBlocked = false
            if !isDemo {
                // The background refresh keeps running for the widget; it just stops alerting.
                Prefs.backgroundAlerts = false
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
            // Also keeps the widget fresh, so it is scheduled whenever the phone is paired.
            if !isDemo && isPaired { BackgroundRefresh.schedule() }
            stopAppsPolling()
        case .active:
            rollDay()
            if appsLoaded && appsNeedPolling { startAppsPolling() }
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
        // The PC reads its mode back from a file the mode agent rewrites a little later, so for a short while after
        // a switch it still says the old one. Keep showing the mode that was switched to until the PC agrees, or two
        // minutes have passed.
        if let held = modeHeld {
            if fresh.mode == held.mode.rawValue || Date() > held.until {
                modeHeld = nil
            } else {
                fresh.mode = held.mode.rawValue
            }
        }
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
        publishSnapshot()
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
        Prefs.backgroundAlerts = false
        BackgroundRefresh.cancel()
        token = nil
        serverURL = nil
        backgroundAlerts = false
        backgroundRefreshBlocked = false
        lastSeenEvents = nil
        appLinks = [:]
        notifyInfo = nil
        resetData()
        showSettings = false
        homeSheet = nil
        pendingPair = nil
        selectedTab = .home
        welcomeNotice = notice
        isPaired = false
        clearWidget()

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
        stopAppsPolling()
        managedApps = []
        appsLoaded = false
        appsError = nil
        appsChecking = false
        appsCheckedAt = nil
        appsNotice = nil
        appNotices = [:]
        appRequests = [:]
        finishedHere = []
        modeNotice = nil
        modeHeld = nil
        photosNotice = nil
        cloudPoll?.cancel()
        cloudPoll = nil
        cloudNotice = nil
        cloudStarting = false
        demoCloudStarted = false
        appPoll?.cancel()
        appPoll = nil
        appNotice = nil
        appStarting = false
        demoAppStarted = false
        pollAtLeastUntil = .distantPast
    }

    private func loadDemoData() {
        let now = Date()
        if let ends = demoBackupEnds, ends <= now {
            demoBackupEnds = nil
            demoLastBackup = ends
        }
        let running = demoScreen == .backup || demoScreen == .running || demoBackupEnds != nil
        var demo = DemoData.status(running: running, lastBackup: demoLastBackup)
        demo.mode = demoMode.rawValue
        demo.photosPaused = demoPhotosPaused
        if demoScreen == .cloudoff && !demoCloudStarted { demo.cloudOff = true; demo.engine = false }
        if demoScreen == .problems { demo = DemoData.withProblems(demo) }
        if demoScreen == .clockclose, let next = demo.backup?.next {
            // The last backup at the very minute of the next run, a day earlier.
            demo.backup?.lastFiles?.at = next.addingTimeInterval(-24 * 3600)
        }
        if demoScreen == .clocknonext { demo.backup?.next = nil }
        if demoScreen == .clocknolast {
            demo.backup?.lastFiles = nil
            demo.backup?.lastDocker = nil
        }
        withAnimation(Self.motion) {
            status = demo
        }
        appLinks = DemoData.links          // in memory only: demo mode never saves anything
        notifyInfo = DemoData.notify
        // "offline": the PC stopped answering 25 minutes ago; its last status stays on screen.
        // "appoff": the program on the PC was closed 40 minutes ago; its guard answers, its last status stays on screen.
        let appOff = demoScreen == .appoff && !demoAppStarted
        statusError = demoScreen == .offline ? APIError.unreachable : appOff ? APIError.appDown(starting: false) : nil
        eventsError = statusError
        lastUpdated = demoScreen == .offline ? now.addingTimeInterval(-25 * 60) : appOff ? now.addingTimeInterval(-40 * 60) : now
        updateBackupRunning()
        if events.isEmpty { events = DemoData.events() }
        eventsLoaded = true
        if report == nil {
            report = DemoData.report(id: nil)
            reportHistory = DemoData.history
        }
        reportLoaded = true
        loadDemoApps()
        rollDay()
        if selectedTab == .events { markEventsSeen() }
    }

    private static func currentDeviceName() -> String {
        let name = UIDevice.current.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "iPhone" : String(name.prefix(40))
    }
}
