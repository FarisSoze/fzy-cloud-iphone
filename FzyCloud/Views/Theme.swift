import SwiftUI
import UIKit

// Direction: a house at night, watched from the pocket.
// One ink-tinted neutral ramp for every surface, the brand blue as the only accent, status colours that only ever mean
// a state, and one night panel per screen where the colour lives (the moon is always the nightly backup).

// MARK: - Colours

enum Theme {
    /// A colour with its own light, dark and Increase Contrast values.
    static func dynamic(light: UInt32, dark: UInt32, lightHigh: UInt32? = nil, darkHigh: UInt32? = nil) -> Color {
        Color(uiColor: UIColor { traits in
            let high = traits.accessibilityContrast == .high
            if traits.userInterfaceStyle == .dark {
                return UIColor(rgbHex: high ? (darkHigh ?? dark) : dark)
            }
            return UIColor(rgbHex: high ? (lightHigh ?? light) : light)
        })
    }

    // Surfaces
    static let page = dynamic(light: 0xF4F5F8, dark: 0x0B0D14)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x141821)
    static let raised = dynamic(light: 0xE9ECF2, dark: 0x1E2330, lightHigh: 0xDDE1E9, darkHigh: 0x2A3040)

    // Text: three roles
    static let ink = dynamic(light: 0x111827, dark: 0xEEF0F5, lightHigh: 0x000000, darkHigh: 0xFFFFFF)
    static let inkSecondary = dynamic(light: 0x4B5565, dark: 0xA3A9B8, lightHigh: 0x2E3646, darkHigh: 0xCDD2DC)
    /// Icons and marks only, never words.
    static let inkMuted = dynamic(light: 0x6B7487, dark: 0x7F879A, lightHigh: 0x4B5565, darkHigh: 0xA3A9B8)

    /// The primary text colour at 8 %: the only kind of border in the app.
    static let hairline = Color(uiColor: UIColor { traits in
        let dark = traits.userInterfaceStyle == .dark
        let high = traits.accessibilityContrast == .high
        return UIColor(rgbHex: dark ? 0xEEF0F5 : 0x111827, alpha: high ? 0.24 : (dark ? 0.10 : 0.08))
    })

    // Accent: the brand blue of the app icon
    static let accent = Color.accentColor
    /// The accent as words on the page (links, the demo capsule).
    static let accentText = dynamic(light: 0x005EBD, dark: 0x4DA3FF, lightHigh: 0x0040A0, darkHigh: 0x82BEFF)
    /// The one filled button: brand blue by day, an off-white by night (white on #0A84FF is too faint for words).
    static let primaryFill = dynamic(light: 0x005EBD, dark: 0xEEF0F5, lightHigh: 0x00449A, darkHigh: 0xFFFFFF)
    static let primaryLabel = dynamic(light: 0xFFFFFF, dark: 0x0B0D14)

    // State: marks and glyphs
    static let good = dynamic(light: 0x1E9E57, dark: 0x4CC38A, lightHigh: 0x13723E, darkHigh: 0x6FD8A3)
    static let warn = dynamic(light: 0xD97706, dark: 0xF5A524, lightHigh: 0xA85A00, darkHigh: 0xFFC155)
    static let bad = dynamic(light: 0xDC2626, dark: 0xEF5056, lightHigh: 0xB01818, darkHigh: 0xFF7479)
    static let neutral = dynamic(light: 0x8A93A6, dark: 0x7F879A, lightHigh: 0x5F687B, darkHigh: 0xA3A9B8)
    /// Amber for words: readable on the page in both appearances.
    static let warnText = dynamic(light: 0xA6520A, dark: 0xF5A524, lightHigh: 0x804000, darkHigh: 0xFFC155)
    /// Red for words (the unpair action).
    static let badText = dynamic(light: 0xC81E1E, dark: 0xFF6B70, lightHigh: 0x9C1010, darkHigh: 0xFF9195)
    /// The count on the Events button, white figures on it in both appearances.
    static let badge = Color(uiColor: UIColor(rgbHex: 0xC62828))
}

/// The night panel's own colours. They never change with the appearance: the panel is always a window at night.
enum Night {
    static let top = Color(uiColor: UIColor(rgbHex: 0x151C30))
    static let bottom = Color(uiColor: UIColor(rgbHex: 0x090C16))
    /// Between the two: used to cut the ring around marks drawn on it.
    static let middle = Color(uiColor: UIColor(rgbHex: 0x0F1424))
    /// Moonlight: the nightly backup, everywhere it appears.
    static let moon = Color(uiColor: UIColor(rgbHex: 0xF3E2B3))
    static let hand = Color(uiColor: UIColor(rgbHex: 0x4DA3FF))
    static let good = Color(uiColor: UIColor(rgbHex: 0x4CC38A))
    static let info = Color(uiColor: UIColor(rgbHex: 0x7DB8FF))
    static let warn = Color(uiColor: UIColor(rgbHex: 0xF5A524))
    static let bad = Color(uiColor: UIColor(rgbHex: 0xF0565B))
    static let label = Color(uiColor: UIColor(rgbHex: 0x9AA3B8))
}

private extension UIColor {
    convenience init(rgbHex hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

// MARK: - Shape and rhythm

enum Radius {
    static let control: CGFloat = 12
    static let card: CGFloat = 18
    static let panel: CGFloat = 24
}

// MARK: - Motion

/// One curve for everything: quick for feedback, a little longer for things that arrive.
enum Motion {
    static let quick = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.18)
    static let standard = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.32)
    static let enter = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.5)

    /// With Reduce Motion: a short fade only.
    static func adaptive(_ reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.15) : standard
    }
}

// MARK: - Status tone

/// The overall feeling of a status: drives the colour and the shape of its mark.
enum StatusTone: Equatable, Sendable {
    case good, warning, bad, neutral

    var color: Color {
        switch self {
        case .good: return Theme.good
        case .warning: return Theme.warn
        case .bad: return Theme.bad
        case .neutral: return Theme.neutral
        }
    }

    /// The state's shape, so it reads without colour too.
    var symbol: String {
        switch self {
        case .good: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .bad: return "xmark.octagon.fill"
        case .neutral: return "minus.circle.fill"
        }
    }
}
