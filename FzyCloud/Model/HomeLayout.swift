import Foundation

/// The parts of the home screen below the status orb, which he can put in any order and hide.
enum HomeSection: String, CaseIterable, Identifiable, Hashable {
    case backup
    case apps
    case control
    case space
    case photos
    case computer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .backup: return "النسخ الاحتياطي"
        case .apps: return "التطبيقات"
        case .control: return "التحكم"
        case .space: return "المساحة"
        case .photos: return "الصور"
        case .computer: return "الكمبيوتر"
        }
    }

    /// The picture in the settings list (the same symbols the sections use).
    var symbol: String {
        switch self {
        case .backup: return "Icon/BackupNow"
        case .apps: return "Icon/OpenApp"
        case .control: return "Icon/Settings"
        case .space: return "Icon/InternalDisk"
        case .photos: return "Icon/NewMedia"
        case .computer: return "Icon/Computer"
        }
    }

    /// The order a new install starts with.
    static let standard: [HomeSection] = [.backup, .apps, .control, .space, .photos, .computer]

    /// A saved order made whole again: unknown names dropped, sections added in a later version put at the end.
    static func order(from saved: [String]) -> [HomeSection] {
        var result: [HomeSection] = []
        for raw in saved {
            if let section = HomeSection(rawValue: raw), !result.contains(section) {
                result.append(section)
            }
        }
        for section in standard where !result.contains(section) {
            result.append(section)
        }
        return result
    }
}
