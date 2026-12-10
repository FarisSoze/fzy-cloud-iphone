import Foundation

/// Everything that can go wrong talking to the PC, with the Arabic text shown to the user.
enum APIError: Error, Equatable {
    case unauthorized(String?)
    case rateLimited(String?)
    case unreachable
    case offline
    case server(Int, String?)
    case badResponse
    case invalidServer
    case cancelled
    /// The PC answers through its guard, but the Fzy Cloud program is closed. `starting`: it is being opened.
    case appDown(starting: Bool)

    var message: String {
        switch self {
        case .unauthorized(let text):
            return text ?? "انفصل هذا الجوال عن الكمبيوتر. اربطه من جديد."
        case .rateLimited(let text):
            return text ?? "محاولات كثيرة غلط. جرّب بعد ربع ساعة."
        case .unreachable:
            return "الكمبيوتر ما يرد. تأكد إنه شغّال ومتصل بالإنترنت."
        case .offline:
            return "الجوال مو متصل بالإنترنت."
        case .server(let code, let text):
            return text ?? "صار خطأ في الكمبيوتر (\(code)). جرّب بعد شوي."
        case .badResponse:
            return "وصل رد غير متوقع من الكمبيوتر."
        case .invalidServer:
            return "عنوان الخادم غلط. لازم يبدأ بـ https."
        case .cancelled:
            return ""
        case .appDown(let starting):
            return starting ? "برنامج Fzy Cloud يشتغل الحين على الكمبيوتر." : "برنامج Fzy Cloud طافي على الكمبيوتر."
        }
    }

    /// The Fzy Cloud program on the PC is closed (the PC itself answers).
    var isAppDown: Bool {
        if case .appDown = self { return true }
        return false
    }

    var isUnreachable: Bool {
        switch self {
        case .unreachable, .offline: return true
        default: return false
        }
    }
}

/// Talks to the desktop app's phone API. A value type with no shared mutable state, safe to use from any task.
struct APIClient: Sendable {
    let baseURL: URL
    let token: String?

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 45
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    // MARK: Endpoints

    func pair(code: String, name: String) async throws -> PairResponse {
        let body = ["code": code, "name": String(name.prefix(40))]
        let response = try await send("POST", "/v1/pair", body: body, authorized: false)
        return try decode(PairResponse.self, from: response.data)
    }

    func status() async throws -> CloudStatus {
        let response = try await send("GET", "/v1/status")
        return try decode(CloudStatus.self, from: response.data)
    }

    func events(limit: Int) async throws -> [CloudEvent] {
        let query = [URLQueryItem(name: "limit", value: String(limit))]
        let response = try await send("GET", "/v1/events", query: query)
        return try decode(EventsResponse.self, from: response.data).events
    }

    func report(id: String?) async throws -> ReportResponse {
        var query: [URLQueryItem] = []
        if let id, !id.isEmpty { query.append(URLQueryItem(name: "id", value: id)) }
        let response = try await send("GET", "/v1/report", query: query)
        return try decode(ReportResponse.self, from: response.data)
    }

    /// 200 = started; 409 = refused with an Arabic reason (already running, drive E missing).
    func startBackup() async throws -> (started: Bool, message: String?) {
        let response = try await send("POST", "/v1/backup", acceptedCodes: [409])
        let result = (try? JSONDecoder().decode(BackupStartResult.self, from: response.data)) ?? BackupStartResult()
        if response.code == 409 { return (false, result.message) }
        return (result.started ?? true, result.message)
    }

    func unpair() async throws {
        _ = try await send("POST", "/v1/unpair")
    }

    /// A read-only key for the Home-screen widget (`fzw_…`): it opens only `GET /v1/status`. Asking again replaces the
    /// previous one on the PC.
    func widgetToken() async throws -> String {
        let response = try await send("POST", "/v1/widget-token")
        let object = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any]
        guard let key = (object?["token"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else {
            throw APIError.badResponse
        }
        return key
    }

    // MARK: Remote control

    func apps() async throws -> AppsResponse {
        let response = try await send("GET", "/v1/apps")
        return try decode(AppsResponse.self, from: response.data)
    }

    /// 200 = started; 409 = refused with an Arabic reason and `result` (`bad` or `needsBackup`).
    func updateApp(project: String, force: Bool) async throws -> AppActionResult {
        let response = try await send("POST", "/v1/apps/update", body: ["project": project, "force": force], acceptedCodes: [409])
        return actionResult(response)
    }

    func restartApp(project: String) async throws -> AppActionResult {
        let response = try await send("POST", "/v1/apps/restart", body: ["project": project], acceptedCodes: [409])
        return actionResult(response)
    }

    /// Asks the PC to look for updates again (takes about a minute; `/v1/apps` says `checking` meanwhile).
    func checkUpdates() async throws -> Bool {
        let response = try await send("POST", "/v1/apps/check")
        let result = try? JSONDecoder().decode(AppActionResult.self, from: response.data)
        return result?.started ?? true
    }

    func setMode(_ mode: PCMode) async throws -> SwitchResult {
        let response = try await send("POST", "/v1/mode", body: ["mode": mode.rawValue])
        return (try? JSONDecoder().decode(SwitchResult.self, from: response.data)) ?? SwitchResult(ok: true, mode: mode.rawValue)
    }

    func setPhotosPaused(_ paused: Bool) async throws -> SwitchResult {
        let response = try await send("POST", "/v1/photos/pause", body: ["paused": paused])
        return (try? JSONDecoder().decode(SwitchResult.self, from: response.data)) ?? SwitchResult(ok: true, paused: paused)
    }

    /// Starts the whole cloud (Docker) again, or stops it to free memory. Works while Docker is off:
    /// the PC program and its own tunnel don't depend on it. 409 = refused, with the reason in `message`.
    func cloud(_ action: String) async throws -> AppActionResult {
        let response = try await send("POST", "/v1/cloud", body: ["action": action], acceptedCodes: [409])
        return actionResult(response)
    }

    /// Opens the Fzy Cloud program on the PC through its guard (it answers even while the program is closed).
    /// 409 = it is already running.
    func startApp() async throws -> AppActionResult {
        let response = try await send("POST", "/v1/app/start", acceptedCodes: [409])
        return actionResult(response)
    }

    private func actionResult(_ response: (data: Data, code: Int)) -> AppActionResult {
        var result = (try? JSONDecoder().decode(AppActionResult.self, from: response.data)) ?? AppActionResult()
        if response.code == 409 {
            result.started = false
            if result.result == nil { result.result = .bad }
        } else if (try? JSONSerialization.jsonObject(with: response.data) as? [String: Any])?["started"] == nil {
            result.started = true
        }
        return result
    }

    // MARK: Plumbing

    private func send(
        _ method: String,
        _ path: String,
        query: [URLQueryItem] = [],
        body: [String: Any]? = nil,
        authorized: Bool = true,
        acceptedCodes: Set<Int> = []
    ) async throws -> (data: Data, code: Int) {
        guard baseURL.scheme?.lowercased() == "https",
              var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidServer
        }
        var basePath = components.path
        while basePath.hasSuffix("/") { basePath.removeLast() }
        components.path = basePath + path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw APIError.invalidServer }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if authorized, let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if method != "GET" {
            request.httpBody = try? JSONSerialization.data(withJSONObject: body ?? [String: Any]())
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }

        let result: (Data, URLResponse)
        do {
            result = try await Self.session.data(for: request)
        } catch {
            throw Self.map(error)
        }
        guard let http = result.1 as? HTTPURLResponse else { throw APIError.badResponse }
        let code = http.statusCode
        if (200..<300).contains(code) || acceptedCodes.contains(code) {
            return (result.0, code)
        }
        let message = Self.serverMessage(in: result.0)
        switch code {
        case 401: throw APIError.unauthorized(message)
        case 429: throw APIError.rateLimited(message)
        case 503 where Self.appDown(in: result.0) != nil: throw APIError.appDown(starting: Self.appDown(in: result.0) ?? false)
        case 502, 503, 504, 520...530: throw APIError.unreachable
        default: throw APIError.server(code, message)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.badResponse
        }
    }

    /// The guard's "program closed" answer: nil when it isn't one, otherwise whether the program is being opened.
    static func appDown(in data: Data) -> Bool? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["appDown"] as? Bool == true else { return nil }
        return object["appStarting"] as? Bool ?? false
    }

    static func serverMessage(in data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        for key in ["error", "message"] {
            if let text = object[key] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return text
            }
        }
        return nil
    }

    /// Turns any thrown error into an `APIError`.
    static func map(_ error: Error) -> APIError {
        if let apiError = error as? APIError { return apiError }
        if error is CancellationError { return .cancelled }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cancelled:
                return .cancelled
            case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
                return .offline
            default:
                return .unreachable
            }
        }
        if error is DecodingError { return .badResponse }
        return .unreachable
    }
}
