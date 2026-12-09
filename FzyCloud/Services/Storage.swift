import Foundation
import Security

/// Keeps the device token in the Keychain (this device only, readable after the first unlock so background refresh works).
enum Keychain {
    private static let service = Bundle.main.bundleIdentifier ?? "FzyCloud"
    private static let account = "device-token"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    static func readToken() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data,
              let token = String(data: data, encoding: .utf8), !token.isEmpty else { return nil }
        return token
    }

    /// Replaces the token in place (adds it only when there is none), so a failed save never loses the working one.
    @discardableResult
    static func saveToken(_ token: String) -> Bool {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(token.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updated = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updated == errSecSuccess { return true }
        guard updated == errSecItemNotFound else { return false }
        var query = baseQuery
        query.merge(attributes) { _, new in new }
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func deleteToken() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}

/// Small settings kept in UserDefaults (never the token).
enum Prefs {
    private static var store: UserDefaults { UserDefaults.standard }

    private enum Key {
        static let server = "server"
        static let deviceName = "deviceName"
        static let deviceId = "deviceId"
        static let lastSeenEvents = "lastSeenEvents"
        static let lastNotified = "lastNotified"
        static let backgroundAlerts = "backgroundAlerts"
        static let lastErrorText = "lastErrorText"
        static let lastErrorSeen = "lastErrorSeen"
        static let manualBackupAt = "manualBackupAt"
        static let appLinks = "appLinks"
        static let notify = "notify"
        static let homeOrder = "homeOrder"
        static let homeHidden = "homeHidden"
    }

    /// The home screen's sections in his order (raw values of `HomeSection`), and the ones he hid.
    static var homeOrder: [String] {
        get { store.stringArray(forKey: Key.homeOrder) ?? [] }
        set { store.set(newValue, forKey: Key.homeOrder) }
    }

    static var homeHidden: [String] {
        get { store.stringArray(forKey: Key.homeHidden) ?? [] }
        set { store.set(newValue, forKey: Key.homeHidden) }
    }

    static var server: URL? {
        get { store.string(forKey: Key.server).flatMap { URL(string: $0) } }
        set { setOrRemove(newValue?.absoluteString, Key.server) }
    }

    static var deviceName: String? {
        get { store.string(forKey: Key.deviceName) }
        set { setOrRemove(newValue, Key.deviceName) }
    }

    static var deviceId: String? {
        get { store.string(forKey: Key.deviceId) }
        set { setOrRemove(newValue, Key.deviceId) }
    }

    /// Time of the newest event the user has seen on the Events tab.
    static var lastSeenEvents: Date? {
        get { date(Key.lastSeenEvents) }
        set { setDate(newValue, Key.lastSeenEvents) }
    }

    /// Time of the newest event a background alert was posted for.
    static var lastNotified: Date? {
        get { date(Key.lastNotified) }
        set { setDate(newValue, Key.lastNotified) }
    }

    static var backgroundAlerts: Bool {
        get { store.bool(forKey: Key.backgroundAlerts) }
        set { store.set(newValue, forKey: Key.backgroundAlerts) }
    }

    /// The backup error the PC reports (`backup.lastError`) and when this phone first saw it.
    /// The PC sends no time for it, so this is how a later successful backup can hide it.
    static var lastErrorText: String? {
        get { store.string(forKey: Key.lastErrorText) }
        set { setOrRemove(newValue, Key.lastErrorText) }
    }

    static var lastErrorSeen: Date? {
        get { date(Key.lastErrorSeen) }
        set { setDate(newValue, Key.lastErrorSeen) }
    }

    /// When this phone last started a backup by hand ("انسخ الآن"). The PC clears `backup.lastError` when such a backup
    /// starts, so an error seen after it can't be older than this.
    static var manualBackupAt: Date? {
        get { date(Key.manualBackupAt) }
        set { setDate(newValue, Key.manualBackupAt) }
    }

    /// Websites of the cloud apps as the PC last sent them (app id → https address).
    static var appLinks: [String: URL] {
        get {
            let raw = store.dictionary(forKey: Key.appLinks) as? [String: String] ?? [:]
            return raw.compactMapValues { URL(string: $0) }
        }
        set {
            if newValue.isEmpty {
                store.removeObject(forKey: Key.appLinks)
            } else {
                store.set(newValue.mapValues { $0.absoluteString }, forKey: Key.appLinks)
            }
        }
    }

    /// ntfy details as the PC last sent them.
    static var notify: NotifyInfo? {
        get {
            guard let raw = store.dictionary(forKey: Key.notify) as? [String: String] else { return nil }
            return NotifyInfo(server: raw["server"], topic: raw["topic"], user: raw["user"])
        }
        set {
            guard let newValue else {
                store.removeObject(forKey: Key.notify)
                return
            }
            var raw: [String: String] = [:]
            raw["server"] = newValue.server
            raw["topic"] = newValue.topic
            raw["user"] = newValue.user
            store.set(raw, forKey: Key.notify)
        }
    }

    private static func setOrRemove(_ value: String?, _ key: String) {
        if let value { store.set(value, forKey: key) } else { store.removeObject(forKey: key) }
    }

    private static func date(_ key: String) -> Date? {
        guard let seconds = store.object(forKey: key) as? Double else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    private static func setDate(_ value: Date?, _ key: String) {
        if let value { store.set(value.timeIntervalSince1970, forKey: key) } else { store.removeObject(forKey: key) }
    }
}
