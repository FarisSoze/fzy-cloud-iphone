import Foundation

/// Why the last status request failed, as far as the headline cares.
enum StatusProblem: Equatable, Sendable {
    /// The phone has no internet.
    case offline
    /// The PC (or the way to it) is not answering.
    case unreachable
    /// The PC answers, but the Fzy Cloud program on it is closed (its guard says so).
    case appDown
    /// Anything else (an error from the PC, an unexpected answer).
    case other
}

/// The big sentence and its tone. Home's header (`AppModel.header`) and the widget (`CloudSnapshot.make`) both come
/// from here, so they always say the same thing.
struct StatusHeadline: Equatable, Sendable {
    var tone: CloudSnapshot.Tone
    var title: String

    /// Nil before the first status (or failure) has arrived.
    static func make(status: CloudStatus?, problem: StatusProblem?) -> StatusHeadline? {
        // The PC being off or out of reach is a state, not a fault: grey, with what we last knew.
        if let problem {
            switch problem {
            case .offline: return StatusHeadline(tone: .neutral, title: "الجوال مو متصل بالإنترنت")
            case .unreachable: return StatusHeadline(tone: .neutral, title: "الكمبيوتر ما يرد")
            case .appDown: return StatusHeadline(tone: .neutral, title: "برنامج الكمبيوتر طافي")
            case .other: return StatusHeadline(tone: .warning, title: "ما قدرت أجيب الحالة")
            }
        }
        guard let status else { return nil }
        if status.cloudOff {
            return StatusHeadline(tone: .neutral, title: "السحابة طافية بطلبك")
        }
        let summary = status.summary?.trimmingCharacters(in: .whitespacesAndNewlines)
        let summaryText = (summary?.isEmpty ?? true) ? nil : summary
        if status.healthy ?? (summaryText == "كل شيء شغّال") {
            return StatusHeadline(tone: .good, title: summaryText ?? "كل شيء شغّال")
        }
        let tone: CloudSnapshot.Tone = status.engine == false ? .bad : .warning
        return StatusHeadline(tone: tone, title: summaryText ?? "فيه شي يحتاج نظرة")
    }
}

extension CloudStatus {
    /// The PC keeps `backup.lastError` until the next backup started by hand, even after later nightly backups worked,
    /// and it sends no time for it. So the phone remembers when it first saw the text and hides it once a newer files
    /// backup exists. The app keeps that memory in its settings; the widget keeps it in the snapshot.
    /// - Parameters:
    ///   - known: the error text remembered so far, and when it was first seen.
    /// - Returns: the memory to keep (nil text = the PC reports no error).
    mutating func hideStaleBackupError(known: String?, seen: Date?, now: Date = Date()) -> (text: String?, seen: Date?) {
        guard let current = backup else { return (known, seen) }
        guard let text = current.lastError?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return (nil, nil)
        }
        let firstSeen = (known == text ? seen : nil) ?? now
        if let okAt = current.lastFiles?.at, okAt > firstSeen {
            backup?.lastError = nil
        }
        return (text, firstSeen)
    }
}
