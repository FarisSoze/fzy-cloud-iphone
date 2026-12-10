import Foundation

// MARK: - GET /v1/status

struct CloudStatus: Equatable, Sendable {
    var time: Date? = nil
    var mode: String? = nil
    var engine: Bool? = nil
    var cloudOff: Bool = false
    var apps: [AppState] = []
    var backup: BackupState? = nil
    var drives: Drives = Drives()
    var photos: PhotoStats? = nil
    var ram: RAMInfo? = nil
    var net: NetInfo? = nil
    var updates: Int = 0
    var summary: String? = nil
    var healthy: Bool? = nil
    /// ntfy details for instant alerts (the PC sends them so the app keeps no addresses of its own).
    var notify: NotifyInfo? = nil
    /// The PC's offset from UTC in minutes; every time the API sends is the PC's local time.
    var utcOffset: Int? = nil
    /// Immich's background processing (thumbnails, faces, search) is paused. Nil from a PC that doesn't say.
    var photosPaused: Bool? = nil
    /// The whole cloud (Docker) being started or stopped on the PC, with its progress line. Nil when nothing ran yet.
    var cloudOp: CloudOp? = nil
    /// The phone's way to the PC: its guard and the guard's own tunnel. Nil from a PC that doesn't say.
    var phoneLink: PhoneLink? = nil
}

extension CloudStatus: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        time = c.date("time")
        mode = c.string("mode")
        engine = c.bool("engine")
        cloudOff = c.bool("cloudOff") ?? false
        apps = c.array(AppState.self, "apps")
        backup = c.object(BackupState.self, "backup")
        drives = c.object(Drives.self, "drives") ?? Drives()
        photos = c.object(PhotoStats.self, "photos")
        ram = c.object(RAMInfo.self, "ram")
        net = c.object(NetInfo.self, "net")
        updates = c.int("updates") ?? 0
        summary = c.string("summary")
        healthy = c.bool("healthy")
        notify = c.object(NotifyInfo.self, "notify")
        utcOffset = c.int("utcOffset")
        photosPaused = c.bool("photosPaused")
        cloudOp = c.object(CloudOp.self, "cloudOp")
        phoneLink = c.object(PhoneLink.self, "phoneLink")
    }
}

struct AppState: Identifiable, Equatable, Sendable {
    var id: String = ""
    var up: Bool? = nil
    var state: String? = nil
    /// The app's website, as the PC sends it (https only).
    var url: URL? = nil

    var isUp: Bool {
        if let up { return up }
        return state?.lowercased() == "running"
    }
}

extension AppState: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        id = (c.string("id") ?? "").lowercased()
        up = c.bool("up")
        state = c.string("state")
        if let text = c.string("url")?.trimmingCharacters(in: .whitespacesAndNewlines),
           let link = URL(string: text),
           link.scheme?.lowercased() == "https",
           let host = link.host, !host.isEmpty {
            url = link
        }
    }
}

/// `notify` in the status: where the ntfy app subscribes for instant alerts.
/// `cloudOp` in the status: starting the cloud again (or stopping it to free memory) on the PC.
struct CloudOp: Equatable, Sendable {
    var busy: Bool = false
    var text: String? = nil
    /// `ok` or `bad` once finished.
    var result: String? = nil
}

extension CloudOp: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        busy = c.bool("busy") ?? false
        text = c.string("text")
        result = c.string("result")
    }
}

/// `phoneLink` in the status. `guard`: the small helper on the PC that keeps the phone's door open and can open the
/// program; `tunnel`: its own Cloudflare tunnel, the one that still works while Docker is off; `dockerTunnel`: the
/// copy of the same tunnel inside Docker.
struct PhoneLink: Equatable, Sendable {
    var known: Bool = false
    var guardUp: Bool = false
    var tunnel: Bool = false
    var dockerTunnel: Bool = false

    /// Both the guard and its tunnel run: the phone can reach the PC even with the cloud or the program off.
    var isSound: Bool { guardUp && tunnel }
}

extension PhoneLink: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        known = c.bool("known") ?? false
        guardUp = c.bool("guard") ?? false
        tunnel = c.bool("tunnel") ?? false
        dockerTunnel = c.bool("dockerTunnel") ?? false
    }
}

struct NotifyInfo: Equatable, Sendable {
    var server: String? = nil
    var topic: String? = nil
    var user: String? = nil
}

extension NotifyInfo: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        server = c.string("server")
        topic = c.string("topic")
        user = c.string("user")
    }
}

// MARK: Backup

enum BackupHealth: Equatable, Sendable {
    case ok, late, failed, running, unknown
}

struct BackupSnapshot: Equatable, Sendable {
    var at: Date? = nil
    var size: Double? = nil
    var errors: Int? = nil
}

extension BackupSnapshot: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        at = c.date("at")
        size = c.double("size")
        errors = c.int("errors")
    }
}

struct BackupFailure: Equatable, Sendable {
    var at: Date? = nil
    var text: String? = nil
    var reason: String? = nil
}

extension BackupFailure: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        at = c.date("at")
        text = c.string("text")
        reason = c.string("reason")
    }
}

struct BackupState: Equatable, Sendable {
    var running: Bool = false
    var phase: String? = nil
    var attached: Bool? = nil
    var lastError: String? = nil
    var lastFail: BackupFailure? = nil
    var lastFiles: BackupSnapshot? = nil
    var lastDocker: BackupSnapshot? = nil
    var next: Date? = nil

    /// The last failure, but only when no later successful files backup cleared it.
    var visibleFailure: BackupFailure? {
        guard let failure = lastFail else { return nil }
        guard let failedAt = failure.at else { return lastFiles?.at == nil ? failure : nil }
        if let okAt = lastFiles?.at, okAt >= failedAt { return nil }
        return failure
    }

    /// Short Arabic reason to show under the backup card, if anything went wrong.
    var failureText: String? {
        if let failure = visibleFailure {
            if let reason = failure.reason?.trimmingCharacters(in: .whitespacesAndNewlines), !reason.isEmpty { return reason }
            if let text = failure.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { return text }
            return "فشلت آخر نسخة احتياطية."
        }
        if let error = lastError?.trimmingCharacters(in: .whitespacesAndNewlines), !error.isEmpty {
            // A Windows path ("logs\backup-now.log") can't be opened from the phone: say what to do instead.
            if error.contains("\\") {
                return "ما اكتملت آخر نسخة بدأتها بنفسك. جرّب «انسخ الآن» مرة ثانية، وإذا تكررت شوف التفاصيل في برنامج الكمبيوتر."
            }
            return error
        }
        return nil
    }

    /// - Parameter isRunning: overrides `running` (a status the PC sent before it stopped answering is not "running now").
    func health(now: Date = Date(), running isRunning: Bool? = nil) -> BackupHealth {
        if isRunning ?? running { return .running }
        if failureText != nil { return .failed }
        guard let lastAt = lastFiles?.at else { return .unknown }
        return now.timeIntervalSince(lastAt) > 36 * 3600 ? .late : .ok
    }
}

extension BackupState: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        running = c.bool("running") ?? false
        phase = c.string("phase")
        attached = c.bool("attached")
        lastError = c.string("lastError")
        lastFail = c.object(BackupFailure.self, "lastFail")
        lastFiles = c.object(BackupSnapshot.self, "lastFiles")
        lastDocker = c.object(BackupSnapshot.self, "lastDocker")
        next = c.date("next")
    }
}

// MARK: Drives, photos, memory, network

struct DriveInfo: Equatable, Sendable {
    var used: Double? = nil
    var free: Double? = nil
    var total: Double? = nil
    var growth: Double? = nil
    var weeksLeft: Double? = nil

    var usedBytes: Double? {
        if let used { return used }
        if let total, let free { return max(total - free, 0) }
        return nil
    }

    var freeBytes: Double? {
        if let free { return free }
        if let total, let used { return max(total - used, 0) }
        return nil
    }

    var fraction: Double? {
        guard let total, total > 0, let usedValue = usedBytes else { return nil }
        return min(max(usedValue / total, 0), 1)
    }
}

extension DriveInfo: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        used = c.double("used")
        free = c.double("free")
        total = c.double("total")
        growth = c.double("growth")
        weeksLeft = c.double("weeksLeft")
    }
}

struct Drives: Equatable, Sendable {
    var f: DriveInfo? = nil
    var e: DriveInfo? = nil
}

extension Drives: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        f = c.object(DriveInfo.self, "f") ?? c.object(DriveInfo.self, "F")
        e = c.object(DriveInfo.self, "e") ?? c.object(DriveInfo.self, "E")
    }
}

struct PhotoStats: Equatable, Sendable {
    var photos: Int? = nil
    var videos: Int? = nil
    var bytes: Double? = nil
}

extension PhotoStats: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        photos = c.int("photos")
        videos = c.int("videos")
        bytes = c.double("bytes")
    }
}

struct RAMInfo: Equatable, Sendable {
    var used: Double? = nil
    var total: Double? = nil
    var cloud: Double? = nil
}

extension RAMInfo: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        used = c.double("used")
        total = c.double("total")
        cloud = c.double("cloud")
    }
}

struct NetInfo: Equatable, Sendable {
    var down: Double? = nil
    var up: Double? = nil
}

extension NetInfo: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        down = c.double("down")
        up = c.double("up")
    }
}

// MARK: - POST /v1/pair, POST /v1/backup

struct PairResponse: Equatable, Sendable {
    var token: String? = nil
    var deviceId: String? = nil
    var name: String? = nil
}

extension PairResponse: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        token = c.string("token")
        deviceId = c.string("deviceId")
        name = c.string("name")
    }
}

struct BackupStartResult: Equatable, Sendable {
    var started: Bool? = nil
    var message: String? = nil
}

extension BackupStartResult: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        started = c.bool("started")
        message = c.string("message") ?? c.string("error")
    }
}
