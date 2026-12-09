import Foundation

// MARK: - PC mode

/// The PC's mode (`mode` in the status, `POST /v1/mode`).
enum PCMode: String, CaseIterable, Identifiable, Sendable {
    case normal, gaming, local

    var id: String { rawValue }

    init?(raw: String?) {
        guard let raw else { return nil }
        self.init(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    /// The option's name in the switcher.
    var title: String {
        switch self {
        case .normal: return "عادي"
        case .gaming: return "ألعاب"
        case .local: return "محلي فقط"
        }
    }

    /// One plain line: what the mode does.
    var explanation: String {
        switch self {
        case .normal:
            return "كل شيء يشتغل من أي مكان."
        case .gaming:
            return "تتوقف معالجة الصور والوصول من برّا عشان الألعاب تمشي بسلاسة. التنبيهات وهذا الجوال يظلون شغّالين."
        case .local:
            return "الخدمات تشتغل في البيت بس. التنبيهات وهذا الجوال يظلون شغّالين."
        }
    }

    /// The confirmation's question.
    var question: String {
        switch self {
        case .normal: return "ترجّع الكمبيوتر للوضع العادي؟"
        case .gaming: return "تحوّل الكمبيوتر لوضع الألعاب؟"
        case .local: return "تحوّل الكمبيوتر لوضع «محلي فقط»؟"
        }
    }

    /// The confirmation's button.
    var confirmTitle: String {
        self == .normal ? "رجّع الوضع العادي" : "حوّل لوضع \(title)"
    }

    /// "الكمبيوتر على الوضع العادي": said after a switch, and by Siri.
    var sentence: String {
        switch self {
        case .normal: return "الكمبيوتر على الوضع العادي"
        case .gaming: return "الكمبيوتر على وضع الألعاب"
        case .local: return "الكمبيوتر على وضع «محلي فقط»"
        }
    }
}

// MARK: - GET /v1/apps

enum AppRunState: Equatable, Sendable {
    case running, partial, stopped, unknown

    init(raw: String?) {
        switch (raw ?? "").lowercased() {
        case "running", "up": self = .running
        case "partial": self = .partial
        case "stopped", "exited", "down": self = .stopped
        default: self = .unknown
        }
    }

    /// About "التطبيق" (masculine).
    var caption: String {
        switch self {
        case .running: return "شغّال"
        case .partial: return "بعضه واقف"
        case .stopped: return "واقف"
        case .unknown: return "حالته مو معروفة"
        }
    }
}

/// The outcome of the latest update or restart (`op.result`).
enum AppOpResult: Equatable, Sendable {
    case ok, bad, needsBackup

    init?(raw: String?) {
        switch (raw ?? "").lowercased() {
        case "ok": self = .ok
        case "bad": self = .bad
        case "needsbackup": self = .needsBackup
        default: return nil
        }
    }
}

/// The latest update or restart on an app, as the PC reports it.
struct AppOperation: Equatable, Sendable {
    var busy: Bool = false
    var text: String? = nil
    var result: AppOpResult? = nil
}

extension AppOperation: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        busy = c.bool("busy") ?? false
        text = c.string("text")?.trimmingCharacters(in: .whitespacesAndNewlines)
        result = AppOpResult(raw: c.string("result"))
    }
}

struct AppRelease: Identifiable, Equatable, Sendable {
    var tag: String = ""
    var date: Date? = nil
    /// The release page (https only).
    var url: URL? = nil
    /// The notes as readable text (markdown noise taken out once, when decoded).
    var text: String = ""

    var id: String { tag }
}

extension AppRelease: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        tag = c.string("tag") ?? ""
        date = ReleaseText.date(c.string("date"))
        url = ReleaseText.webURL(c.string("url"))
        text = ReleaseText.clean(c.string("body") ?? "")
    }
}

struct AppNotes: Equatable, Sendable {
    var current: String? = nil
    var releases: [AppRelease] = []
}

extension AppNotes: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        current = c.string("current")
        // Each tag once, so the list has stable identities.
        var seen = Set<String>()
        releases = c.array(AppRelease.self, "releases").filter { !$0.tag.isEmpty && seen.insert($0.tag).inserted }
    }
}

struct AppContainer: Identifiable, Equatable, Sendable {
    var name: String = ""
    var state: AppRunState = .unknown
    var status: String? = nil
    var update: Bool = false

    var id: String { name }
}

extension AppContainer: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        name = c.string("name") ?? ""
        state = AppRunState(raw: c.string("state"))
        status = c.string("status")
        update = c.bool("update") ?? false
    }
}

/// One app (a Docker project) the PC runs.
struct ManagedApp: Identifiable, Equatable, Sendable {
    var project: String = ""
    /// `photos|drive|pass|papers` for the four home apps.
    var cloudApp: CloudApp? = nil
    var title: String = ""
    var state: AppRunState = .unknown
    var update: Bool = false
    var version: String? = nil
    var notes: AppNotes? = nil
    var containers: [AppContainer] = []
    var op: AppOperation? = nil

    var id: String { project }

    var isBusy: Bool { op?.busy ?? false }

    /// The Arabic tile name for the four home apps, otherwise the PC's title.
    var displayName: String { cloudApp?.title ?? title }

    /// The product name under the Arabic one ("Immich"), when they differ.
    var productName: String? {
        guard cloudApp != nil else { return nil }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// The newest release tag, if the PC sent notes.
    var latestTag: String? { notes?.releases.first?.tag }
}

extension ManagedApp: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        project = c.string("project") ?? ""
        cloudApp = c.string("id").flatMap { CloudApp(rawValue: $0.lowercased()) }
        title = c.string("title") ?? project
        state = AppRunState(raw: c.string("state"))
        update = c.bool("update") ?? false
        version = c.string("version")
        notes = c.object(AppNotes.self, "notes")
        var names = Set<String>()
        containers = c.array(AppContainer.self, "containers").filter { !$0.name.isEmpty && names.insert($0.name).inserted }
        op = c.object(AppOperation.self, "op")
    }
}

struct AppsResponse: Equatable, Sendable {
    var apps: [ManagedApp] = []
    var checking: Bool = false
    var checkedAt: Date? = nil
    var mode: String? = nil
    var photosPaused: Bool? = nil
}

extension AppsResponse: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        var projects = Set<String>()
        apps = c.array(ManagedApp.self, "apps").filter { !$0.project.isEmpty && projects.insert($0.project).inserted }
        checking = c.bool("checking") ?? false
        checkedAt = c.date("checkedAt")
        mode = c.string("mode")
        photosPaused = c.bool("photosPaused")
    }
}

// MARK: - Actions

/// `POST /v1/apps/update` and `/v1/apps/restart`: 200 started, 409 refused with an Arabic reason.
struct AppActionResult: Equatable, Sendable {
    var started: Bool = false
    var message: String? = nil
    var result: AppOpResult? = nil
}

extension AppActionResult: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        started = c.bool("started") ?? false
        message = c.string("message") ?? c.string("error")
        result = AppOpResult(raw: c.string("result"))
    }
}

/// `POST /v1/mode` and `POST /v1/photos/pause`.
struct SwitchResult: Equatable, Sendable {
    var ok: Bool = false
    var mode: String? = nil
    var paused: Bool? = nil
    var message: String? = nil
}

extension SwitchResult: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: JSONKey.self)
        self.init()
        ok = c.bool("ok") ?? false
        mode = c.string("mode")
        paused = c.bool("paused")
        message = c.string("message") ?? c.string("error")
    }
}

// MARK: - Release notes as plain text

/// Turns GitHub release notes (markdown) into readable lines: no headings marks, links, images, HTML, code fences,
/// "by @someone in …" credits or bare addresses. Bullets become "•".
enum ReleaseText {
    private static let isoFull: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    /// Release dates come from GitHub in UTC ("…Z"); anything else is read like the PC's other times.
    static func date(_ raw: String?) -> Date? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return isoPlain.date(from: text) ?? isoFull.date(from: text) ?? APIDate.parse(text)
    }

    static func webURL(_ raw: String?) -> URL? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: text),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    /// Mostly Arabic text reads right to left; release notes are usually English.
    static func isArabic(_ text: String) -> Bool {
        var arabic = 0
        var latin = 0
        for scalar in text.unicodeScalars.prefix(400) {
            switch scalar.value {
            case 0x0600...0x06FF, 0x0750...0x077F, 0xFB50...0xFDFF, 0xFE70...0xFEFF: arabic += 1
            case 0x41...0x5A, 0x61...0x7A: latin += 1
            default: break
            }
        }
        return arabic > latin
    }

    static func clean(_ raw: String, limit: Int = 4000) -> String {
        var source = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        source = source.replacingOccurrences(of: #"(?s)<!--.*?-->"#, with: "", options: .regularExpression)
        source = source.replacingOccurrences(of: #"(?is)<details>.*?</details>"#, with: "", options: .regularExpression)

        var lines: [String] = []
        var inFence = false
        for rawLine in source.components(separatedBy: "\n") {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                inFence.toggle()
                continue
            }
            if inFence { continue }
            // Horizontal rules and table separators.
            if line.range(of: #"^[-*_=|:\s]{3,}$"#, options: .regularExpression) != nil { continue }

            var bullet = false
            while line.hasPrefix(">") {
                line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
            if line.hasPrefix("#") {
                line = String(line.drop(while: { $0 == "#" })).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") {
                line = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                bullet = true
            }
            // Checkboxes in lists.
            line = line.replacingOccurrences(of: #"^\[[ xX]\]\s*"#, with: "", options: .regularExpression)
            line = inline(line)
            if line.lowercased().contains("full changelog") { continue }

            if line.isEmpty {
                if let last = lines.last, !last.isEmpty { lines.append("") }
                continue
            }
            lines.append(bullet ? "• " + line : line)
        }
        while let last = lines.last, last.isEmpty { lines.removeLast() }

        var text = lines.joined(separator: "\n")
        if text.count > limit {
            let cut = text.prefix(limit)
            if let lastBreak = cut.lastIndex(of: "\n") {
                text = String(cut[..<lastBreak])
            } else {
                text = String(cut)
            }
            text += "\n…"
        }
        return text
    }

    /// Inline markdown and HTML inside one line.
    private static func inline(_ input: String) -> String {
        var line = input
        let rules: [(String, String)] = [
            (#"!\[[^\]]*\]\([^)]*\)"#, ""),                         // images
            (#"\[([^\]]+)\]\([^)]*\)"#, "$1"),                      // links → their words
            (#"<(https?://[^>]+)>"#, ""),                           // autolinks
            (#"</?[A-Za-z][^>]*>"#, ""),                            // HTML tags
            (#"\s+by\s+@[\w.-]+(\s+in\s+\S+)?"#, ""),              // "by @someone in https://…"
            (#"@[\w-]+/[\w.-]+#\d+"#, ""),                         // owner/repo#123
            (#"https?://\S+"#, ""),                                 // bare addresses
            (#"\(\s*#\d+\s*\)"#, ""),                               // "(#1234)"
            (#":[a-z0-9_+-]+:"#, ""),                               // :emoji: shortcodes
            (#"\*\*|__|~~|`"#, ""),                                 // bold, strike, code
            (#"(^|\s)[*_](\S[^*_]*\S|\S)[*_](?=\s|[.,;:!?)]|$)"#, "$1$2") // *italic* / _italic_
        ]
        for (pattern, template) in rules {
            line = line.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        line = line.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        line = line.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        line = line.trimmingCharacters(in: .whitespaces)
        // A line left with only punctuation ("in", ":", "-") after the credits went is noise.
        if line.range(of: #"^[\p{P}\p{S}\s]*$"#, options: .regularExpression) != nil { return "" }
        return line
    }
}
