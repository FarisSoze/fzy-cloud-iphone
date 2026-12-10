import Foundation

/// The widget's own look at the PC: `GET /v1/status` with the read-only key the app saved (`WidgetAuth`), so the
/// widget stays current while the app is closed. Only `getTimeline` calls this; the gallery preview never does, and the
/// demo mode never saves a key, so it never reaches the network either.
enum StatusFetch {
    enum Outcome {
        case status(CloudStatus)
        /// The PC refused the widget's key (401): the app asks for a new one.
        case rejected
        case failed(StatusProblem)
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 10
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    static func status(_ auth: WidgetAuth) async -> Outcome {
        guard let url = auth.statusURL else { return .failed(.other) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(auth.token)", forHTTPHeaderField: "Authorization")

        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch {
            return .failed(problem(for: error))
        }
        guard let http = result.1 as? HTTPURLResponse else { return .failed(.other) }
        switch http.statusCode {
        case 200..<300:
            guard let status = decode(result.0) else { return .failed(.other) }
            return .status(status)
        case 401:
            return .rejected
        case 503 where Self.isAppDown(result.0):
            return .failed(.appDown)
        case 502, 503, 504, 520...530:
            return .failed(.unreachable)
        default:
            return .failed(.other)
        }
    }

    /// The guard on the PC answers 503 {"appDown":true} while the Fzy Cloud program is closed.
    private static func isAppDown(_ data: Data) -> Bool {
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["appDown"] as? Bool == true
    }

    /// The PC sends its local time without a zone and says its offset in the same answer (`utcOffset`): when that
    /// differs from what this extension remembered, the answer is read again with the right offset.
    private static func decode(_ data: Data) -> CloudStatus? {
        guard let first = try? JSONDecoder().decode(CloudStatus.self, from: data) else { return nil }
        guard let minutes = first.utcOffset, minutes != APIDate.offsetMinutes else { return first }
        APIDate.offsetMinutes = minutes
        return (try? JSONDecoder().decode(CloudStatus.self, from: data)) ?? first
    }

    private static func problem(for error: Error) -> StatusProblem {
        guard let urlError = error as? URLError else { return .unreachable }
        switch urlError.code {
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
            return .offline
        default:
            return .unreachable
        }
    }
}
