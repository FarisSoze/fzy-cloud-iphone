import Foundation

/// Fake data for demo mode and simulator screenshots. Never touches the network or the Keychain.
enum DemoData {
    static let server = URL(string: "https://cloud.example.com")
    static let links: [String: URL] = Dictionary(uniqueKeysWithValues: CloudApp.allCases.compactMap { app in
        URL(string: "https://\(app.rawValue).example.com").map { (app.rawValue, $0) }
    })
    static let notify = NotifyInfo(server: "https://ntfy.example.com", topic: "home-cloud", user: "me")
    static let deviceName = "آيفون"

    private static func at(daysAgo: Int, hour: Int, minute: Int) -> Date {
        let calendar = Fmt.calendar
        let today = calendar.startOfDay(for: Date())
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    private static func lastNightly() -> Date {
        let today = at(daysAgo: 0, hour: 4, minute: 41)
        return today <= Date() ? today : at(daysAgo: 1, hour: 4, minute: 41)
    }

    private static func nextNightly() -> Date {
        let today = at(daysAgo: 0, hour: 4, minute: 30)
        return today > Date() ? today : at(daysAgo: -1, hour: 4, minute: 30)
    }

    static func status(running: Bool, lastBackup: Date?) -> CloudStatus {
        var status = CloudStatus()
        status.time = Date()
        status.mode = "normal"
        status.engine = true
        status.cloudOff = false
        status.phoneLink = PhoneLink(known: true, guardUp: true, tunnel: true, dockerTunnel: true)
        status.apps = CloudApp.allCases.map { AppState(id: $0.rawValue, up: true, state: "running", url: links[$0.rawValue]) }

        var backup = BackupState()
        backup.running = running
        backup.phase = running ? "files" : ""
        backup.attached = true
        let filesAt = lastBackup ?? lastNightly()
        backup.lastFiles = BackupSnapshot(at: filesAt, size: 561_490_111_003, errors: 0)
        backup.lastDocker = BackupSnapshot(at: filesAt.addingTimeInterval(146), size: 41_778_413_568, errors: 0)
        backup.next = nextNightly()
        status.backup = backup

        status.drives = Drives(
            f: DriveInfo(used: 1_268_000_000_000, free: 732_398_934_016, total: 2_000_398_934_016),
            e: DriveInfo(used: 2_410_000_000_000, free: 1_590_787_030_016, total: 4_000_787_030_016)
        )
        status.photos = PhotoStats(photos: 105_458, videos: 33_229, bytes: 453_989_732_962)
        status.ram = RAMInfo(used: 21_400_000_000, total: 34_359_738_368, cloud: 9_600_000_000)
        status.net = NetInfo(down: 2.4, up: 0.6)
        status.updates = 1
        status.summary = "كل شيء شغّال"
        status.healthy = true
        return status
    }

    static func events() -> [CloudEvent] {
        let now = Date()
        let nightly = lastNightly()
        let list: [CloudEvent] = [
            CloudEvent(id: "demo-1", time: now.addingTimeInterval(-12 * 60), kind: .ok,
                       text: "رجع الاتصال بالإنترنت بعد انقطاع قصير"),
            CloudEvent(id: "demo-2", time: now.addingTimeInterval(-55 * 60), kind: .warn,
                       text: "تطبيق الصور (Immich) تأخر في الرد شوي، ورجع طبيعي"),
            CloudEvent(id: "demo-3", time: now.addingTimeInterval(-2 * 3600), kind: .info,
                       text: "فيه تحديث جاهز للأوراق (Paperless)"),
            CloudEvent(id: "demo-4", time: nightly.addingTimeInterval(146), kind: .ok,
                       text: "اكتملت نسخة قواعد البيانات (\u{2066}39 GB\u{2069})"),
            CloudEvent(id: "demo-5", time: nightly, kind: .ok,
                       text: "اكتملت النسخة الليلية لملفات السحابة (\u{2066}523 GB\u{2069})"),
            CloudEvent(id: "demo-6", time: at(daysAgo: 1, hour: 23, minute: 40), kind: .ok,
                       text: "رجع الوضع العادي واشتغلت كل التطبيقات"),
            CloudEvent(id: "demo-7", time: at(daysAgo: 1, hour: 21, minute: 5), kind: .info,
                       text: "تشغّل وضع الألعاب، والسحابة طفت مؤقتاً"),
            CloudEvent(id: "demo-8", time: at(daysAgo: 2, hour: 14, minute: 5), kind: .bad,
                       text: "تطبيق كلمات السر (Vaultwarden) وقف 3 دقايق ورجع اشتغل لحاله"),
            CloudEvent(id: "demo-9", time: at(daysAgo: 2, hour: 4, minute: 44), kind: .ok,
                       text: "اكتملت النسخة الليلية")
        ]
        return list.sorted { ($0.time ?? .distantPast) > ($1.time ?? .distantPast) }
    }

    /// A history entry the way the desktop writes it (Report.cs): each date in its own left-to-right isolate, and the
    /// title is "تقرير الأسبوع " + range.
    private static func ref(_ id: String, _ from: String, _ to: String, made: String) -> ReportRef {
        let range = "\u{2066}\(from)\u{2069} – \u{2066}\(to)\u{2069}"
        return ReportRef(id: id, range: range, made: made, title: "تقرير الأسبوع " + range)
    }

    static let history: [ReportRef] = [
        ref("2026-12-05", "29 Nov", "5 Dec", made: "2026-12-05T09:00:00"),
        ref("2026-11-28", "22 Nov", "28 Nov", made: "2026-11-28T09:00:00"),
        ref("2026-11-21", "15 Nov", "21 Nov", made: "2026-11-21T09:00:00")
    ]

    static func report(id: String?) -> WeeklyReport {
        let ref = history.first(where: { $0.id == id }) ?? history[0]
        let older = ref.id != history[0].id

        var report = WeeklyReport()
        report.id = ref.id
        report.made = ref.made
        report.auto = true
        report.title = ref.title
        report.range = ref.range
        // The desktop's lines, in its order and words (sizes in its GB format for the demo drives).
        report.lines = [
            "📸 أُضيف هالأسبوع 412 صورة و38 فيديو",
            older ? "💾 النسخ الاحتياطي: 6 من 7 أيام (ناقص \u{2066}24 Nov\u{2069})" : "💾 النسخ الاحتياطي: كل الأيام السبعة ✅",
            "🗄️ قرص النسخ E: الفاضي \u{2066}1482 GB\u{2069} · زاد \u{2066}48 GB\u{2069} · يكفي تقريبًا 7 شهر",
            "☁️ قرص السحابة F: الفاضي \u{2066}682 GB\u{2069} · زاد \u{2066}9.1 GB\u{2069} · يكفي تقريبًا 16 شهر",
            "⚠️ صار تنبيهين هالأسبوع، آخرها: تطبيق الصور (Immich) تأخر في الرد شوي، ورجع طبيعي",
            "⬆️ فيه تحديث جاهز لبرنامج واحد"
        ]
        report.photos = ReportPhotos(total: 105_458, videos: 33_229, added: 412, videosAdded: 38)
        report.backups = ReportBackups(
            nights: older ? 6 : 7,
            missing: older ? ["\u{2066}24 Nov\u{2069}"] : [],
            errors: 0,
            docker: older ? 6 : 7,
            latestSize: 561_490_111_003,
            latestAt: lastNightly()
        )
        report.f = DriveInfo(used: 1_268_000_000_000, free: 732_398_934_016, total: 2_000_398_934_016,
                             growth: 9_800_000_000, weeksLeft: 70)
        report.e = DriveInfo(used: 2_410_000_000_000, free: 1_590_787_030_016, total: 4_000_787_030_016,
                             growth: 52_000_000_000, weeksLeft: 30)
        report.problems = ReportProblems(
            bad: 1,
            warn: 1,
            items: [
                CloudEvent(id: "report-1", time: Date().addingTimeInterval(-55 * 60), kind: .warn,
                           text: "تطبيق الصور (Immich) تأخر في الرد شوي، ورجع طبيعي"),
                CloudEvent(id: "report-2", time: at(daysAgo: 2, hour: 14, minute: 5), kind: .bad,
                           text: "تطبيق كلمات السر (Vaultwarden) وقف 3 دقايق ورجع اشتغل لحاله")
            ]
        )
        report.updates = 1
        return report
    }

    /// `/v1/apps` for demo mode: the photos app has an update with notes, the papers app is updating right now.
    static func apps() -> [ManagedApp] {
        let photosNotes = """
        ## Highlights
        * **Faster timeline** when scrolling through large libraries by @someone in https://example.com/pull/101
        * Face grouping is more accurate for photos taken in low light
        * New *map view* filters: by year and by album ([docs](https://example.com/docs))

        ## Fixes
        - Videos recorded on newer phones play without stutter
        - Sharing links no longer expire one day early

        <!-- internal note -->
        **Full Changelog**: https://example.com/compare/v1.132.0...v1.133.0
        """
        let olderNotes = """
        ### What's changed
        - Smaller thumbnails on the phone, same quality
        - `Backup` screen shows how many files are left
        """

        func container(_ name: String, _ status: String, update: Bool = false) -> AppContainer {
            AppContainer(name: name, state: .running, status: status, update: update)
        }

        let photos = ManagedApp(
            project: "immich",
            cloudApp: .photos,
            title: "Immich",
            state: .running,
            update: true,
            version: "v1.132.0",
            notes: AppNotes(current: "v1.132.0", releases: [
                AppRelease(tag: "v1.133.0", date: at(daysAgo: 2, hour: 18, minute: 20),
                           url: URL(string: "https://example.com/releases/v1.133.0"), text: ReleaseText.clean(photosNotes)),
                AppRelease(tag: "v1.132.1", date: at(daysAgo: 9, hour: 11, minute: 5),
                           url: URL(string: "https://example.com/releases/v1.132.1"), text: ReleaseText.clean(olderNotes))
            ]),
            containers: [
                container("immich_server", "Up 3 hours (healthy)", update: true),
                container("immich_machine_learning", "Up 3 hours (healthy)", update: true),
                container("immich_postgres", "Up 3 hours (healthy)"),
                container("immich_redis", "Up 3 hours (healthy)")
            ],
            op: nil
        )
        let drive = ManagedApp(
            project: "opencloud", cloudApp: .drive, title: "OpenCloud", state: .running, update: false,
            version: "v2.0.1", notes: nil,
            containers: [container("opencloud", "Up 2 days (healthy)")],
            op: AppOperation(busy: false, text: "رجع اشتغل", result: .ok)
        )
        let pass = ManagedApp(
            project: "vaultwarden", cloudApp: .pass, title: "Vaultwarden", state: .running, update: false,
            version: "1.33.2", notes: nil,
            containers: [container("vaultwarden", "Up 2 days (healthy)")],
            op: nil
        )
        let papers = ManagedApp(
            project: "paperless", cloudApp: .papers, title: "Paperless", state: .partial, update: true,
            version: "v2.14.7", notes: AppNotes(current: "v2.14.7", releases: [
                AppRelease(tag: "v2.15.0", date: at(daysAgo: 4, hour: 9, minute: 40),
                           url: URL(string: "https://example.com/releases/v2.15.0"),
                           text: ReleaseText.clean("- Better text recognition for Arabic receipts\n- Faster search"))
            ]),
            containers: [
                container("paperless_webserver", "Restarting", update: true),
                container("paperless_db", "Up 2 days (healthy)"),
                container("paperless_broker", "Up 2 days (healthy)")
            ],
            op: AppOperation(busy: true, text: "ينزّل النسخة الجديدة…", result: nil)
        )
        let alerts = ManagedApp(
            project: "ntfy", cloudApp: nil, title: "ntfy", state: .running, update: false,
            version: "v2.11.0", notes: nil,
            containers: [container("ntfy", "Up 2 days")],
            op: nil
        )
        var monitor = ManagedApp(
            project: "uptime-kuma", cloudApp: nil, title: "Uptime Kuma", state: .stopped, update: false,
            version: nil, notes: nil,
            containers: [container("uptime-kuma", "Exited (0) 5 hours ago")],
            op: nil
        )
        monitor.containers[0].state = .stopped
        return [photos, drive, pass, papers, alerts, monitor]
    }

    /// The demo with things wrong (`-screen problems`): the passwords app stopped, drive E unplugged, and this
    /// morning's backup failed because of it.
    static func withProblems(_ base: CloudStatus) -> CloudStatus {
        var status = base
        status.apps = status.apps.map { app in
            app.id == CloudApp.pass.rawValue ? AppState(id: app.id, up: false, state: "exited", url: app.url) : app
        }
        status.summary = "تطبيق كلمات السر واقف"
        status.healthy = false
        status.backup?.attached = false
        let filesAt = at(daysAgo: 2, hour: 4, minute: 41)
        status.backup?.lastFiles?.at = filesAt
        status.backup?.lastDocker?.at = filesAt.addingTimeInterval(146)
        status.backup?.lastFail = BackupFailure(
            at: at(daysAgo: 0, hour: 4, minute: 30),
            text: nil,
            reason: "قرص النسخ E غير موصّل، فما بدأت النسخة."
        )
        status.drives.e = nil
        return status
    }
}
