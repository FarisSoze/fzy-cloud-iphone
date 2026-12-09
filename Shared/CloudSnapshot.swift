import Foundation

/// What the Home-screen widget shows. Built into both the app and the widget (project.yml lists `Shared` in both).
///
/// The app writes it after every status refresh into the App Group's container, and the widget writes it after its own
/// fetch (`WidgetAuth`). It holds display facts only: never the device token, the PC's address or anything else from
/// the pairing.
struct CloudSnapshot: Codable, Equatable {
    static let appGroup = "group.io.github.farissoze.fzycloud"
    /// The group the owner's sideload certificate actually grants (it drops ours). Another of the owner's apps shares this
    /// container and keeps its own UserDefaults keys there, so this app only ever uses its own two files in it.
    static let signerGroup = "group.65170c5db5fc6542.1"
    static let widgetKind = "FzyCloudStatus"
    private static let fileName = "widget-status.json"

    enum Tone: String, Codable {
        case good, warning, bad, neutral
    }

    /// Always true now (unpairing deletes the file); a false one, from an older version, counts as nothing saved.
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
    /// The PC's `backup.lastError` and when this phone first saw it. The error has no time of its own, so this memory
    /// is what hides it once a newer backup worked (see `CloudStatus.hideStaleBackupError`), in the app and the widget.
    var backupErrorText: String? = nil
    var backupErrorSeen: Date? = nil

    // MARK: The shared container

    /// The groups to try, in order. The app and the widget run this same code, so they always pick the same folder:
    /// the signer's group first, then our own, then any name a signer lists in `ALTAppGroups` (one that renames the
    /// group by adding a team id).
    static var appGroups: [String] {
        var groups = [signerGroup, appGroup]
        if let extra = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] {
            for group in extra where !groups.contains(group) {
                groups.append(group)
            }
        }
        return groups
    }

    /// The App Group's folder, or nil when no group is available (an unsigned build, or a signer that dropped them all).
    static var containerURL: URL? {
        for group in appGroups {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
                return url
            }
        }
        return nil
    }

    /// One of this app's own files in the shared container.
    static func sharedFile(_ name: String) -> URL? {
        containerURL?.appendingPathComponent(name, isDirectory: false)
    }

    static func read() -> CloudSnapshot? {
        guard let url = sharedFile(fileName),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CloudSnapshot.self, from: data)
    }

    /// - Returns: false when there is no shared container (nothing was written).
    @discardableResult
    static func write(_ snapshot: CloudSnapshot) -> Bool {
        guard let url = sharedFile(fileName),
              let data = try? JSONEncoder().encode(snapshot) else { return false }
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            return false
        }
    }

    /// - Returns: true when there was a file to remove.
    @discardableResult
    static func delete() -> Bool {
        guard let url = sharedFile(fileName), FileManager.default.fileExists(atPath: url.path) else { return false }
        return (try? FileManager.default.removeItem(at: url)) != nil
    }

    // MARK: From a status

    /// What the widget shows for a status. The app (after each refresh) and the widget (after its own fetch) both build
    /// the snapshot here, so they always agree. Nil before there is anything to say (no status and no failure yet).
    /// - Parameters:
    ///   - status: the last status from the PC (kept while it is not answering).
    ///   - problem: why the last request failed; nil when it worked.
    ///   - updatedAt: when the PC last answered.
    static func make(status: CloudStatus?, problem: StatusProblem?, updatedAt: Date?) -> CloudSnapshot? {
        guard let headline = StatusHeadline.make(status: status, problem: problem) else { return nil }
        let backup = status?.backup
        return CloudSnapshot(
            paired: true,
            tone: headline.tone,
            title: headline.title,
            live: status != nil && problem == nil,
            lastBackup: backup?.lastFiles?.at,
            backupFailed: backup?.health(running: false) == .failed,
            mode: status?.mode,
            photosPaused: status?.photosPaused ?? false,
            updatedAt: updatedAt
        )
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
