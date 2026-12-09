import SwiftUI
import UIKit

// MARK: - Colour

/// The app's colours. Surfaces and words come from the asset catalog (each has light, dark and Increase Contrast
/// variants, checked for 4.5:1 on the surfaces they sit on). State fills for dots, rings and the status orb are the
/// system colours: they are graphics, never words.
enum Palette {
    /// The page behind everything.
    static let canvas = Color("Canvas")
    /// Raised panels.
    static let surface = Color("Surface")
    /// Wells inside a panel (snapshot tiles, empty ring tracks).
    static let well = Color("Well")
    /// Panel edges and separators.
    static let hairline = Color("Hairline")

    /// Secondary words: times, sizes, captions.
    static let inkMuted = Color("InkMuted")
    static let inkGood = Color("InkGood")
    static let inkWarn = Color("InkWarn")
    static let inkBad = Color("InkBad")

    /// The one prominent button: near-black by day, near-white by night.
    static let cta = Color("CTA")
    static let ctaInk = Color("CTAInk")
    static let badge = Color("BadgeFill")

    static let good = Color(uiColor: .systemGreen)
    static let warn = Color(uiColor: .systemOrange)
    static let bad = Color(uiColor: .systemRed)
    static let idle = Color(uiColor: .systemGray)
}

/// The overall feeling of a status. Used by `AppModel.header`.
enum StatusTone: Equatable, Sendable {
    case good, warning, bad, neutral

    /// Fill for graphics (the orb, dots, the page glow).
    var fill: Color {
        switch self {
        case .good: return Palette.good
        case .warning: return Palette.warn
        case .bad: return Palette.bad
        case .neutral: return Palette.idle
        }
    }

    /// Colour for words in this tone.
    var ink: Color {
        switch self {
        case .good: return Palette.inkGood
        case .warning: return Palette.inkWarn
        case .bad: return Palette.inkBad
        case .neutral: return Palette.inkMuted
        }
    }

    /// The tone's shape, so it reads without colour too.
    var glyph: String {
        switch self {
        case .good: return "Icon/StatusGood"
        case .warning: return "Icon/StatusWarning"
        case .bad: return "Icon/StatusProblem"
        case .neutral: return "Icon/Dash"
        }
    }

    /// For notices: the tone's status shape, or information for a neutral notice.
    var noticeSymbol: String {
        switch self {
        case .good: return "Icon/StatusGood"
        case .warning: return "Icon/StatusWarning"
        case .bad: return "Icon/StatusProblem"
        case .neutral: return "Icon/StatusInfo"
        }
    }
}

// MARK: - Motion

/// Motion tokens. Curves are Emil Kowalski's: a strong ease-out for things that enter or answer a touch, a strong
/// ease-in-out for things that move on screen, the iOS drawer curve for panels that open. Nothing uses ease-in.
enum Motion {
    /// Entering, exiting, answering a touch.
    static func out(_ duration: Double) -> Animation {
        Animation.timingCurve(0.23, 1, 0.32, 1, duration: duration)
    }

    /// Something already on screen moving or morphing.
    static func inOut(_ duration: Double) -> Animation {
        Animation.timingCurve(0.77, 0, 0.175, 1, duration: duration)
    }

    /// A panel opening or closing (iOS drawer curve).
    static func drawer(_ duration: Double) -> Animation {
        Animation.timingCurve(0.32, 0.72, 0, 1, duration: duration)
    }

    /// Press feedback: 160 ms, strong ease-out.
    static let press: Animation = out(0.16)
    /// The dock's selection pill: a spring, so a second tap mid-flight retargets from where it is.
    static let indicator: Animation = .spring(duration: 0.34, bounce: 0.12)
    /// With Reduce Motion: a short fade replaces movement.
    static let gentle: Animation = .easeOut(duration: 0.2)

    /// The animation to use for a change, or the gentle fade when Reduce Motion is on.
    static func choose(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? gentle : animation
    }
}
