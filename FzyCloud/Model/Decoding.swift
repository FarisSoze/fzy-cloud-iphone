import Foundation

/// A coding key that can be written as a string literal, so models can decode with `c.double("used")`.
struct JSONKey: CodingKey, ExpressibleByStringLiteral {
    let stringValue: String
    let intValue: Int?

    init(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    init?(intValue: Int) {
        self.stringValue = String(intValue)
        self.intValue = intValue
    }

    init(stringLiteral value: String) {
        self.init(stringValue: value)
    }
}

/// Decodes one element of an array without failing the whole array when that element is broken.
struct Lossy<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

/// Tolerant readers: every value is optional, numbers may arrive as Int, Double or String.
extension KeyedDecodingContainer where K == JSONKey {
    func string(_ key: JSONKey) -> String? {
        if let value = try? decodeIfPresent(String.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return String(value) }
        return nil
    }

    /// Only finite values below 1e18 (no "inf", "nan" or absurd sizes), so the formatters can always turn them into Int.
    func double(_ key: JSONKey) -> Double? {
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return value.isFinite && abs(value) < 1e18 ? value : nil }
        if let value = try? decodeIfPresent(Int64.self, forKey: key) { return Double(value) }
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            return Double(text.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isFinite && abs($0) < 1e18 ? $0 : nil }
        }
        return nil
    }

    func int(_ key: JSONKey) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = double(key), value.isFinite, abs(value) < 9.0e15 { return Int(value.rounded()) }
        if let flag = try? decodeIfPresent(Bool.self, forKey: key) { return flag ? 1 : 0 }
        return nil
    }

    func bool(_ key: JSONKey) -> Bool? {
        if let value = try? decodeIfPresent(Bool.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value != 0 }
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            switch text.lowercased() {
            case "true", "1", "yes": return true
            case "false", "0", "no": return false
            default: return nil
            }
        }
        return nil
    }

    func date(_ key: JSONKey) -> Date? {
        guard let text = string(key) else { return nil }
        return APIDate.parse(text)
    }

    func object<T: Decodable>(_ type: T.Type, _ key: JSONKey) -> T? {
        try? decodeIfPresent(T.self, forKey: key)
    }

    func array<T: Decodable>(_ type: T.Type, _ key: JSONKey) -> [T] {
        let items = try? decodeIfPresent([Lossy<T>].self, forKey: key)
        return (items ?? []).compactMap { $0.value }
    }
}

/// The PC sends its own local time without a zone: "yyyy-MM-ddTHH:mm:ss" (and once "yyyy-MM-dd HH:mm:ss").
/// `/v1/status` says how far the PC is from UTC (`utcOffset`, minutes); until then the phone's own offset is assumed.
/// The strings are read as UTC wall-clock time and then moved by that offset, so the formatters never change.
enum APIDate {
    private static let offsetKey = "serverUTCOffsetMinutes"

    /// The PC's offset from UTC in minutes, remembered between launches.
    static var offsetMinutes: Int {
        get {
            if let value = UserDefaults.standard.object(forKey: offsetKey) as? Int { return value }
            return TimeZone.current.secondsFromGMT() / 60
        }
        set { UserDefaults.standard.set(newValue, forKey: offsetKey) }
    }

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = format
        return formatter
    }

    private static let withT = makeFormatter("yyyy-MM-dd'T'HH:mm:ss")
    private static let withSpace = makeFormatter("yyyy-MM-dd HH:mm:ss")
    private static let minutesT = makeFormatter("yyyy-MM-dd'T'HH:mm")
    private static let minutesSpace = makeFormatter("yyyy-MM-dd HH:mm")
    private static let dayOnly = makeFormatter("yyyy-MM-dd")

    static func parse(_ raw: String) -> Date? {
        guard let wallClock = parseWallClock(raw) else { return nil }
        return wallClock.addingTimeInterval(-Double(offsetMinutes) * 60)
    }

    private static func parseWallClock(_ raw: String) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 10 else { return nil }
        if text.count == 10 { return dayOnly.date(from: text) }

        let characters = Array(text)
        let separator = characters[10]
        if characters.count >= 19 {
            let head = String(characters[0..<19])
            let formatter = separator == "T" ? withT : withSpace
            if let date = formatter.date(from: head) { return date }
        }
        if characters.count >= 16 {
            let head = String(characters[0..<16])
            let formatter = separator == "T" ? minutesT : minutesSpace
            if let date = formatter.date(from: head) { return date }
        }
        return dayOnly.date(from: String(characters[0..<10]))
    }
}
