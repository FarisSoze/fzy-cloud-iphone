import Foundation

/// Display formatting. Always Western digits, Gregorian dates, Arabic words.
enum Fmt {
    /// Gregorian calendar in the phone's time zone (even if the phone uses the Hijri calendar). Made once; the zone follows the phone.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }()

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    private static let weekdays = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]

    private static let grouped: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    /// Wraps text in a left-to-right isolate so numbers and Latin text sit correctly inside Arabic sentences.
    static func ltr(_ text: String) -> String {
        "\u{2066}\(text)\u{2069}"
    }

    /// Wraps sizes and speeds inside a sentence from the PC ("ورجع للكمبيوتر 9.6 GB من الذاكرة") in left-to-right isolates,
    /// so they don't show as "GB 9.6". Text that already carries isolates is left as it is.
    static func isolateNumbers(_ text: String) -> String {
        guard !text.contains("\u{2066}") else { return text }
        return text.replacingOccurrences(
            of: #"\d[\d.,]*\s?(?:[KMGTP]?B|Mbps)(?![A-Za-z])"#,
            with: "\u{2066}$0\u{2069}",
            options: .regularExpression
        )
    }

    /// Arabic counted nouns: 1 and 2 have their own words, 3–10 take the plural, 11 and up the singular.
    /// `counted(3, one: "أسبوع واحد", two: "أسبوعين", few: "أسابيع", many: "أسبوع")` → "3 أسابيع".
    static func counted(_ number: Int, one: String, two: String, few: String, many: String) -> String {
        switch number {
        case 1: return one
        case 2: return two
        case 3...10: return "\(number) \(few)"
        default: return "\(count(number)) \(many)"
        }
    }

    /// "523 GB", "1.8 TB" (binary units, like Windows shows them), isolated left-to-right so it never shows as "GB 523".
    /// A no-break space keeps the number and its unit on one line.
    static func bytes(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return "—" }
        let units = ["B", "KB", "MB", "GB", "TB", "PB"]
        var amount = value
        var index = 0
        while amount >= 1024, index < units.count - 1 {
            amount /= 1024
            index += 1
        }
        let number: String
        if index == 0 {
            number = String(Int(amount))
        } else if amount < 10 {
            number = decimal(amount)
        } else {
            // Beyond Int's range `Int(_:)` would crash: show a dash instead.
            guard let whole = Int(exactly: amount.rounded()) else { return "—" }
            number = String(whole)
        }
        return ltr("\(number)\u{00A0}\(units[index])")
    }

    /// "105,458"
    static func count(_ value: Int?) -> String {
        guard let value else { return "—" }
        return grouped.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// One decimal at most, "2.0" becomes "2".
    static func decimal(_ value: Double, digits: Int = 1) -> String {
        guard value.isFinite else { return "—" }
        var text = String(format: "%.\(digits)f", value)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }

    /// "4:41 ص" / "10:30 م", with a no-break space so "ص" never ends up alone on the next line.
    static func time(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let hour12 = hour % 12 == 0 ? 12 : hour % 12
        let minuteText = minute < 10 ? "0\(minute)" : "\(minute)"
        return "\(hour12):\(minuteText)\u{00A0}\(hour < 12 ? "ص" : "م")"
    }

    /// "5 Dec" (with the year when it is not this year), isolated left-to-right.
    static func shortDate(_ date: Date, now: Date = Date()) -> String {
        let cal = calendar
        let parts = cal.dateComponents([.year, .month, .day], from: date)
        let month = months[min(max((parts.month ?? 1) - 1, 0), 11)]
        var text = "\(parts.day ?? 1) \(month)"
        if let year = parts.year, year != cal.component(.year, from: now) {
            text += " \(year)"
        }
        return ltr(text)
    }

    /// "اليوم 4:41 ص", "أمس 4:30 ص", "بكرة 4:30 ص", otherwise "5 Dec".
    static func relative(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "—" }
        let cal = calendar
        if cal.isDate(date, inSameDayAs: now) { return "اليوم \(time(date))" }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: yesterday) {
            return "أمس \(time(date))"
        }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(date, inSameDayAs: tomorrow) {
            return "بكرة \(time(date))"
        }
        return shortDate(date, now: now)
    }

    /// Section titles for the events list: "اليوم", "أمس", "الخميس 4 Dec".
    static func dayTitle(_ date: Date, now: Date = Date()) -> String {
        let cal = calendar
        if cal.isDate(date, inSameDayAs: now) { return "اليوم" }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: yesterday) {
            return "أمس"
        }
        let weekday = cal.component(.weekday, from: date)
        let name = weekdays[min(max(weekday - 1, 0), 6)]
        return "\(name) \(shortDate(date, now: now))"
    }

    /// Network speed in Mbit/s: "2.4", "38".
    static func speed(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return "—" }
        return value < 10 ? decimal(value) : (Int(exactly: value.rounded()).map { String($0) } ?? "—")
    }

    /// PC mode label.
    static func mode(_ raw: String?) -> String {
        switch (raw ?? "").lowercased() {
        case "normal": return "عادي"
        case "gaming": return "ألعاب"
        case "local": return "محلي فقط"
        case "": return "—"
        default: return raw ?? "—"
        }
    }

    /// What the running backup is doing now.
    static func backupPhase(_ raw: String?) -> String {
        let phase = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        switch phase.lowercased() {
        case "files": return "ينسخ ملفات السحابة…"
        case "docker": return "ينسخ قواعد البيانات… التطبيقات واقفة دقايق وترجع لحالها"
        case "": return "يجهّز النسخة…"
        default: return phase
        }
    }
}
