import Foundation

// MARK: - GET /v1/events

enum EventKind: String, Equatable, Sendable {
    case ok, info, warn, bad

    init(raw: String?) {
        switch (raw ?? "").lowercased() {
        case "ok", "success", "good": self = .ok
        case "warn", "warning": self = .warn
        case "bad", "error", "fail", "failed": self = .bad
        default: self = .info
        }
    }

    /// Problems that count for the tab badge and background alerts.
    var isAlert: Bool { self == .warn || self == .bad }
}

struct CloudEvent: Identifiable, Equatable, Sendable {
    var id: String
    var time: Date?
    var kind: EventKind
    var text: String

    /// Gives repeated events (same time, kind and text) their own stable identity.
    static func uniqued(_ list: [CloudEvent]) -> [CloudEvent] {
        var seen: [String: Int] = [:]
        return list.map { event in
            let count = seen[event.id, default: 0]
            seen[event.id] = count + 1
            guard count > 0 else { return event }
            var copy = event
            copy.id = "\(event.id)#\(count)"
            return copy
        }
    }
}

extension CloudEvent: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        let rawTime = c.string("t") ?? c.string("time") ?? ""
        let kind = EventKind(raw: c.string("kind"))
        let text = c.string("text") ?? ""
        self.init(id: "\(rawTime)|\(kind.rawValue)|\(text)", time: APIDate.parse(rawTime), kind: kind, text: text)
    }
}

struct EventsResponse: Sendable {
    var events: [CloudEvent] = []
}

extension EventsResponse: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init(events: CloudEvent.uniqued(c.array(CloudEvent.self, "events")))
    }
}

// MARK: - GET /v1/report

/// A line of text with a position-based identity, for static lists inside one report.
struct IndexedText: Identifiable, Equatable, Sendable {
    let id: Int
    let text: String
}

extension Array where Element == String {
    var indexedTexts: [IndexedText] {
        enumerated().map { IndexedText(id: $0.offset, text: $0.element) }
    }
}

struct ReportPhotos: Equatable, Sendable {
    var total: Int? = nil
    var videos: Int? = nil
    var added: Int? = nil
    var videosAdded: Int? = nil
}

extension ReportPhotos: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        total = c.int("total")
        videos = c.int("videos")
        added = c.int("added")
        videosAdded = c.int("videosAdded")
    }
}

struct ReportBackups: Equatable, Sendable {
    var nights: Int? = nil
    var missing: [String] = []
    var errors: Int? = nil
    var docker: Int? = nil
    var latestSize: Double? = nil
    var latestAt: Date? = nil
}

extension ReportBackups: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        nights = c.int("nights")
        missing = c.array(String.self, "missing")
        errors = c.int("errors")
        docker = c.int("docker")
        latestSize = c.double("latestSize")
        latestAt = c.date("latestAt")
    }
}

struct ReportProblems: Equatable, Sendable {
    var bad: Int? = nil
    var warn: Int? = nil
    var items: [CloudEvent] = []
}

extension ReportProblems: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        bad = c.int("bad")
        warn = c.int("warn")
        items = CloudEvent.uniqued(c.array(CloudEvent.self, "items"))
    }
}

struct WeeklyReport: Identifiable, Equatable, Sendable {
    var id: String = ""
    var made: String? = nil
    var from: String? = nil
    var to: String? = nil
    var auto: Bool? = nil
    var since: String? = nil
    var title: String? = nil
    var range: String? = nil
    var lines: [String] = []
    var photos: ReportPhotos? = nil
    var backups: ReportBackups? = nil
    var e: DriveInfo? = nil
    var f: DriveInfo? = nil
    var problems: ReportProblems? = nil
    var updates: Int? = nil
}

extension WeeklyReport: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        id = c.string("id") ?? ""
        made = c.string("made")
        from = c.string("from")
        to = c.string("to")
        auto = c.bool("auto")
        since = c.string("since")
        title = c.string("title")
        range = c.string("range")
        lines = c.array(String.self, "lines")
        photos = c.object(ReportPhotos.self, "photos")
        backups = c.object(ReportBackups.self, "backups")
        e = c.object(DriveInfo.self, "e")
        f = c.object(DriveInfo.self, "f")
        problems = c.object(ReportProblems.self, "problems")
        updates = c.int("updates")
    }
}

struct ReportRef: Identifiable, Equatable, Sendable {
    var id: String = ""
    var range: String? = nil
    var made: String? = nil
    var title: String? = nil

    var label: String {
        if let range, !range.isEmpty { return range }
        if let title, !title.isEmpty { return title }
        return id
    }
}

extension ReportRef: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        id = c.string("id") ?? ""
        range = c.string("range")
        made = c.string("made")
        title = c.string("title")
    }
}

struct ReportResponse: Sendable {
    var report: WeeklyReport? = nil
    var history: [ReportRef] = []
}

extension ReportResponse: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        report = c.object(WeeklyReport.self, "report")
        history = c.array(ReportRef.self, "history").filter { !$0.id.isEmpty }
    }
}

// MARK: - Pairing link

/// `fzycloud://pair?s=<https server>&c=<one-time code>`
struct PairLink: Equatable, Sendable {
    let server: URL
    let code: String

    init?(url: URL) {
        guard url.scheme?.lowercased() == "fzycloud",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let target = (components.host ?? "").lowercased()
        guard target == "pair" || components.path.lowercased().contains("pair") else { return nil }
        let items = components.queryItems ?? []
        guard let serverText = items.first(where: { $0.name == "s" })?.value,
              let rawCode = items.first(where: { $0.name == "c" })?.value else { return nil }
        // The PC's codes are base64url: keep only that part, so a period or bracket stuck to the link is never sent
        // (a wrong code counts toward the PC's 15-minute block).
        let code = String(rawCode.trimmingCharacters(in: .whitespacesAndNewlines).prefix(while: { character in
            character.isASCII && (character.isLetter || character.isNumber || character == "-" || character == "_")
        }))
        guard !code.isEmpty,
              let server = URL(string: serverText.trimmingCharacters(in: .whitespacesAndNewlines)),
              server.scheme?.lowercased() == "https",
              let host = server.host, !host.isEmpty else { return nil }
        self.server = server
        self.code = code
    }

    /// Finds a pairing link inside any text (for example a pasted message).
    init?(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = trimmed.range(of: "fzycloud://", options: .caseInsensitive) else { return nil }
        let tail = trimmed[start.lowerBound...]
        let firstWord = tail.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).first
        let word = firstWord.map { String($0) } ?? String(tail)
        let candidate = word.trimmingCharacters(in: Self.trailingPunctuation)
        guard let url = URL(string: candidate) else { return nil }
        self.init(url: url)
    }

    /// What a sentence or a chat app often sticks right after a link: . , ; : ! ? ) ] } >, quote marks, » and the
    /// Arabic comma and semicolon. The link itself starts with "fzycloud://", so trimming both ends only ever cuts its tail.
    private static let trailingPunctuation = CharacterSet(charactersIn: ".,;:!?)]}>\"'”’»،؛")
}
