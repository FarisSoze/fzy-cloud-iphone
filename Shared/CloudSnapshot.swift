import Foundation

/// What the Home-screen widget shows. Built into both the app and the widget (project.yml lists `Shared` in both).
///
/// The app writes it after every status refresh into the App Group's container; the widget only reads it. It holds
/// display facts only: never the device token, the PC's address or anything else from the pairing.
struct CloudSnapshot: Codable, Equatable {
    static let appGroup = "group.io.github.farissoze.fzycloud.emil"
    static let widgetKind = "FzyCloudStatus"
    private static let fileName = "widget-status.json"

    enum Tone: String, Codable {
        case good, warning, bad, neutral
    }

    /// False once the phone is unpaired: the widget then asks to open the app.
    var paired: Bool
    var tone: Tone
    /// The big sentence on Home ("كل شيء شغّال", "الكمبيوتر ما يرد").
    var title: String
    /// The status came from the PC just now (false while it is not answering).
    var live: Bool
    var lastBackup: Date?
    var backupFailed: Bool
    /// `normal|gaming|local`
    var mode: String?
    var photosPaused: Bool
    /// When the PC last answered.
    var updatedAt: Date?

    // MARK: The shared container

    /// The App Group's folder, or nil when the group isn't available (an unsigned build, or a signer that dropped it).
    /// A signer that renames the group (adding a team id) lists the new name in `ALTAppGroups`.
    static var containerURL: URL? {
        var groups = [appGroup]
        if let extra = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] {
            groups += extra.filter { $0 != appGroup }
        }
        for group in groups {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
                return url
            }
        }
        return nil
    }

    static func read() -> CloudSnapshot? {
        guard let url = containerURL?.appendingPathComponent(fileName),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CloudSnapshot.self, from: data)
    }

    /// - Returns: false when there is no shared container (nothing was written).
    @discardableResult
    static func write(_ snapshot: CloudSnapshot) -> Bool {
        guard let url = containerURL?.appendingPathComponent(fileName),
              let data = try? JSONEncoder().encode(snapshot) else { return false }
        do {
            try data.write(to: url, options: [.atomic])
            return true
        } catch {
            return false
        }
    }

    /// The same facts without the time they were fetched: what decides whether the widget needs redrawing now.
    func sameContent(as other: CloudSnapshot?) -> Bool {
        guard var other else { return false }
        other.updatedAt = updatedAt
        return other == self
    }

    // MARK: Words

    var modeTitle: String {
        switch (mode ?? "").lowercased() {
        case "normal": return "عادي"
        case "gaming": return "ألعاب"
        case "local": return "محلي فقط"
        default: return "—"
        }
    }

    /// "اليوم 4:41 ص", "أمس 4:30 ص", otherwise "5 Dec". Western digits, Gregorian calendar, the phone's time zone.
    static func relative(_ date: Date, now: Date = Date()) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let hour12 = hour % 12 == 0 ? 12 : hour % 12
        let clock = "\(hour12):\(minute < 10 ? "0" : "")\(minute)\u{00A0}\(hour < 12 ? "ص" : "م")"
        if calendar.isDate(date, inSameDayAs: now) { return "اليوم \(clock)" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "أمس \(clock)"
        }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let day = calendar.dateComponents([.day, .month], from: date)
        let month = months[min(max((day.month ?? 1) - 1, 0), 11)]
        return "\u{2066}\(day.day ?? 1) \(month)\u{2069}"
    }
}
