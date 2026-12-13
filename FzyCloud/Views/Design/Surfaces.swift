import SwiftUI
import UIKit

// MARK: - Panels

/// A raised panel: the surface colour, continuous corners, a hairline edge. By day a soft two-layer shadow lifts it off
/// the page; by night a lit top edge does the same job (shadows vanish on black).
struct PanelBackground: View {
    private let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    init(cornerRadius: CGFloat = 28) {
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let dark = colorScheme == .dark
        shape
            .fill(Palette.surface)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: dark
                            ? [Color.white.opacity(0.14), Color.white.opacity(0.04)]
                            : [Palette.hairline, Palette.hairline],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: dark ? 1 : 0.5
                )
            }
            .shadow(color: Color.black.opacity(dark ? 0 : 0.04), radius: 1, x: 0, y: 1)
            .shadow(color: Color.black.opacity(dark ? 0 : 0.06), radius: 22, x: 0, y: 12)
    }
}

/// Content on a `PanelBackground`.
struct Panel<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(padding: CGFloat = 20, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                PanelBackground()
            }
    }
}

/// A thin separator inside a panel.
struct Hairline: View {
    init() {}

    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 0.5)
            .accessibilityHidden(true)
    }
}

// MARK: - Text blocks

/// A screen's own large title (the app has no navigation bars).
struct ScreenTitle: View {
    private let title: String
    private let subtitle: String?

    init(_ title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.largeTitle.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 16)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A section's name above its panel, with an optional "these are old numbers" line under it.
struct SectionHeading: View {
    private let title: String
    private let note: String?

    init(_ title: String, note: String? = nil) {
        self.title = title
        self.note = note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let note {
                Label {
                    Text(note)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    FzyGlyph("Status/Stale", size: 18, relativeTo: .footnote, renderingMode: .original)
                        .accessibilityHidden(true)
                }
                .font(.footnote)
                .foregroundStyle(Palette.inkMuted)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A tinted message: a warning, a failure, or a note.
struct Notice: View {
    private let text: String
    private let tone: StatusTone

    init(_ text: String, tone: StatusTone = .warning) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            FzyGlyph(tone.medallion, size: 19, relativeTo: .subheadline, renderingMode: .original)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(tone.fill.opacity(0.13), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A small name over its value. One VoiceOver stop: the name, then the value.
struct Fact: View {
    private let symbol: String
    private let title: String
    private let value: String
    private let valueInk: Color

    init(symbol: String, title: String, value: String, valueInk: Color = Color.primary) {
        self.symbol = symbol
        self.title = title
        self.value = value
        self.valueInk = valueInk
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(title)
            } icon: {
                FzyGlyph(symbol, size: 13, relativeTo: .footnote)
            }
            .font(.footnote)
            .foregroundStyle(Palette.inkMuted)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// A row in a panel: a name (with an optional symbol) and its value on the far side; the value goes under the name
/// at accessibility sizes. One VoiceOver stop: the name, then the value.
struct ValueRow: View {
    private let symbol: String?
    private let title: String
    private let value: String
    private let valueInk: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    init(symbol: String? = nil, title: String, value: String, valueInk: Color = Palette.inkMuted) {
        self.symbol = symbol
        self.title = title
        self.value = value
        self.valueInk = valueInk
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    name
                    Text(value)
                        .foregroundStyle(valueInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    name
                    Spacer(minLength: 8)
                    Text(value)
                        .foregroundStyle(valueInk)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .font(.body)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }

    @ViewBuilder
    private var name: some View {
        if let symbol {
            Label {
                Text(title)
            } icon: {
                FzyGlyph(symbol, size: 16, relativeTo: .body)
                    .foregroundStyle(Palette.inkMuted)
            }
        } else {
            Text(title)
        }
    }
}

/// Square service tiles with a hairline edge for similarly colored panels.
struct TileIcon: View {
    private let name: String
    private let size: CGFloat

    init(name: String, size: CGFloat) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .accessibilityIgnoresInvertColors()
            .frame(width: size, height: size)
            .overlay {
                // Matches the vector tile’s corner radius.
                RoundedRectangle(cornerRadius: size * 0.236, style: .circular)
                    .strokeBorder(Palette.hairline, lineWidth: 0.5)
            }
            .accessibilityHidden(true)
    }
}

/// A floating "working…" capsule.
struct LoadingCapsule: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(text)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: Capsule())
        .overlay {
            Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5)
        }
        .shadow(color: Color.black.opacity(0.12), radius: 16, x: 0, y: 6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Empty and failure states

/// A calm, centred state: a symbol in a soft circle, a title, a line of help, and an optional action.
struct EmptyState: View {
    private let symbol: String
    private let title: String
    private let message: String
    private let actionTitle: String?
    private let action: (() async -> Void)?
    @State private var working = false
    @ScaledMetric(relativeTo: .title) private var circle: CGFloat = 76

    init(
        symbol: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() async -> Void)? = nil
    ) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(spacing: 14) {
            FzyGlyph(symbol, size: 28, relativeTo: .title)
                .foregroundStyle(Palette.inkMuted)
                .frame(width: min(circle, 140), height: min(circle, 140))
                .background(Palette.well, in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Palette.inkMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button {
                    guard !working else { return }
                    working = true
                    Task {
                        await action()
                        working = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        if working {
                            ProgressView()
                        }
                        Text(actionTitle)
                    }
                }
                .buttonStyle(QuietCapsule())
                .disabled(working)
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 20)
    }
}

/// "Couldn't load" that names the real cause: the phone's internet, the PC, or something else.
struct LoadFailure: View {
    private let error: APIError
    /// What did not load, e.g. "الأحداث".
    private let what: String
    private let retry: () async -> Void

    init(error: APIError, what: String, retry: @escaping () async -> Void) {
        self.error = error
        self.what = what
        self.retry = retry
    }

    var body: some View {
        EmptyState(
            symbol: symbol,
            title: title,
            message: message,
            actionTitle: "جرّب مرة ثانية",
            action: retry
        )
    }

    private var symbol: String {
        switch error {
        case .offline: return "Icon/Offline"
        case .unreachable: return "Icon/StatusUnreachable"
        default: return "Icon/StatusWarning"
        }
    }

    private var title: String {
        switch error {
        case .offline: return "الجوال مو متصل بالإنترنت"
        case .unreachable: return "الكمبيوتر ما يرد"
        default: return "ما قدرت أجيب \(what)"
        }
    }

    private var message: String {
        switch error {
        case .offline: return "تأكد من الواي فاي أو بيانات الجوال وجرّب مرة ثانية."
        case .unreachable: return "ممكن يكون طافي أو على وضع الألعاب. تأكد إنه شغّال ومتصل بالإنترنت."
        default: return error.message
        }
    }
}

// MARK: - Page

/// Frosted glass behind the status bar, so page content that scrolls up under the clock stays out of its way
/// (the pages have no navigation bars of their own).
struct StatusBarScrim: View {
    init() {}

    var body: some View {
        Color.clear
            .frame(height: 0)
            .background(.ultraThinMaterial, ignoresSafeAreaEdges: .top)
            .accessibilityHidden(true)
    }
}

/// The page colour with a faint wash of the state's colour at the very top. Barely there on purpose: the state is
/// said by the words and the mark, and the page stays calm by day and by night.
struct GlowBackdrop: View {
    private let tint: Color
    @Environment(\.colorScheme) private var colorScheme

    init(tint: Color) {
        self.tint = tint
    }

    var body: some View {
        let dark = colorScheme == .dark
        Palette.canvas
            .overlay(alignment: .top) {
                RadialGradient(
                    colors: [tint.opacity(dark ? 0.10 : 0.07), tint.opacity(0)],
                    center: .top,
                    startRadius: 0,
                    endRadius: 340
                )
                .frame(height: 400)
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

// MARK: - Buttons

/// Press feedback for anything tappable: scale 0.97 in 160 ms on a strong ease-out. With Reduce Motion it dims instead.
struct PressScale: ButtonStyle {
    private let scale: CGFloat

    init(scale: CGFloat = 0.97) {
        self.scale = scale
    }

    func makeBody(configuration: Configuration) -> some View {
        PressScaleLabel(configuration: configuration, scale: scale)
    }
}

private struct PressScaleLabel: View {
    private let configuration: ButtonStyleConfiguration
    private let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(configuration: ButtonStyleConfiguration, scale: CGFloat) {
        self.configuration = configuration
        self.scale = scale
    }

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// The one strong action on a screen: a full-width capsule, ink-black by day and pearl-white by night.
struct ProminentCapsule: ButtonStyle {
    init() {}

    func makeBody(configuration: Configuration) -> some View {
        CapsuleLabel(configuration: configuration, kind: .prominent, fullWidth: true)
    }
}

/// A secondary action: a soft tinted capsule.
struct QuietCapsule: ButtonStyle {
    private let fullWidth: Bool

    init(fullWidth: Bool = false) {
        self.fullWidth = fullWidth
    }

    func makeBody(configuration: Configuration) -> some View {
        CapsuleLabel(configuration: configuration, kind: .quiet, fullWidth: fullWidth)
    }
}

/// A destructive action (unpair): red words on a pale red capsule.
struct DestructiveCapsule: ButtonStyle {
    init() {}

    func makeBody(configuration: Configuration) -> some View {
        CapsuleLabel(configuration: configuration, kind: .destructive, fullWidth: true)
    }
}

private enum CapsuleKind {
    case prominent, quiet, destructive
}

private struct CapsuleLabel: View {
    private let configuration: ButtonStyleConfiguration
    private let kind: CapsuleKind
    private let fullWidth: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(configuration: ButtonStyleConfiguration, kind: CapsuleKind, fullWidth: Bool) {
        self.configuration = configuration
        self.kind = kind
        self.fullWidth = fullWidth
    }

    var body: some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 52)
            .background(background, in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.75 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }

    private var foreground: Color {
        guard isEnabled else { return Palette.inkMuted }
        switch kind {
        case .prominent: return Palette.ctaInk
        case .quiet: return Color.primary
        case .destructive: return Palette.inkBad
        }
    }

    private var background: Color {
        switch kind {
        case .prominent: return isEnabled ? Palette.cta : Palette.well
        case .quiet: return Color.primary.opacity(0.07)
        case .destructive: return Palette.bad.opacity(0.12)
        }
    }
}
