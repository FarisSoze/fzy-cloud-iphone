import Foundation
import UIKit

/// The four home-cloud apps shown as tiles on Home.
enum CloudApp: String, CaseIterable, Identifiable {
    case photos, drive, pass, papers

    var id: String { rawValue }

    /// Arabic tile name.
    var title: String {
        switch self {
        case .photos: return "الصور"
        case .drive: return "الملفات"
        case .pass: return "كلمات السر"
        case .papers: return "الأوراق"
        }
    }

    /// Name of the native app that opens it.
    var appName: String {
        switch self {
        case .photos: return "Immich"
        case .drive: return "OpenCloud"
        case .pass: return "Bitwarden"
        case .papers: return "Swift Paperless"
        }
    }

    var imageName: String {
        switch self {
        case .photos: return "Tile/Photos"
        case .drive: return "Tile/Files"
        case .pass: return "Tile/Passwords"
        case .papers: return "Tile/Papers"
        }
    }

    /// Custom schemes (all listed in LSApplicationQueriesSchemes).
    var nativeURL: URL {
        switch self {
        case .photos: return URL(string: "immich://")!
        case .drive: return URL(string: "opencloud://")!
        case .pass: return URL(string: "bitwarden://")!
        case .papers: return URL(string: "x-paperless://v1/close_filter")!
        }
    }

    var appStoreURL: URL {
        switch self {
        case .photos: return URL(string: "https://apps.apple.com/app/id1613945652")!
        case .drive: return URL(string: "https://apps.apple.com/app/id6743121005")!
        case .pass: return URL(string: "https://apps.apple.com/app/id1137397744")!
        case .papers: return URL(string: "https://apps.apple.com/app/id6448698521")!
        }
    }
}

/// Opens apps, Safari and the App Store.
@MainActor
enum AppLauncher {
    static let ntfyAppURL = URL(string: "ntfy://")!
    static let ntfyStoreURL = URL(string: "https://apps.apple.com/app/ntfy/id1625396347")!

    static func isInstalled(_ app: CloudApp) -> Bool {
        UIApplication.shared.canOpenURL(app.nativeURL)
    }

    /// The native app when installed, otherwise the website in Safari.
    /// Without the app and before the PC has sent the website's address, the App Store page is the useful place.
    static func open(_ app: CloudApp, web: URL?) {
        if isInstalled(app) {
            open(app.nativeURL)
        } else if let web {
            open(web)
        } else {
            openStore(app)
        }
    }

    static func openStore(_ app: CloudApp) {
        open(app.appStoreURL)
    }

    static func copyLink(_ url: URL) {
        UIPasteboard.general.string = url.absoluteString
        UIAccessibility.post(notification: .announcement, argument: "تم نسخ الرابط")
    }

    static var isNtfyInstalled: Bool {
        UIApplication.shared.canOpenURL(ntfyAppURL)
    }

    static func openNtfy() {
        open(isNtfyInstalled ? ntfyAppURL : ntfyStoreURL)
    }

    static func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        open(url)
    }

    static func open(_ url: URL) {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
}
