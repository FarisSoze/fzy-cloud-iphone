import Foundation

/// What the widget needs to fetch the status on its own: the PC's address and the widget's read-only key (`fzw_…`,
/// from `POST /v1/widget-token`). That key opens only `GET /v1/status`; the phone's own device token (`fzy_…`) never
/// goes here. Kept as `widget-auth.json` in the App Group's container, next to the snapshot.
struct WidgetAuth: Codable, Equatable {
    static let fileName = "widget-auth.json"

    var server: String
    var token: String
    /// The PC answered 401 to the widget: the app asks for a new key the next time it reaches the PC.
    var rejected: Bool? = nil

    /// `{server}/v1/status`, https only (like the app's own client).
    var statusURL: URL? {
        guard let base = URL(string: server), base.scheme?.lowercased() == "https",
              var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        var basePath = components.path
        while basePath.hasSuffix("/") { basePath.removeLast() }
        components.path = basePath + "/v1/status"
        components.query = nil
        return components.url
    }

    static func read() -> WidgetAuth? {
        guard let url = CloudSnapshot.sharedFile(fileName),
              let data = try? Data(contentsOf: url),
              let auth = try? JSONDecoder().decode(WidgetAuth.self, from: data),
              !auth.token.isEmpty else { return nil }
        return auth
    }

    /// - Returns: false when there is no shared container (nothing was written).
    @discardableResult
    static func write(_ auth: WidgetAuth) -> Bool {
        guard let url = CloudSnapshot.sharedFile(fileName),
              let data = try? JSONEncoder().encode(auth) else { return false }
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
        guard let url = CloudSnapshot.sharedFile(fileName), FileManager.default.fileExists(atPath: url.path) else { return false }
        return (try? FileManager.default.removeItem(at: url)) != nil
    }
}
