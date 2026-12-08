import SwiftUI
import UIKit

// MARK: - Surfaces

/// A quiet card: the raised neutral with a hairline, no shadow.
private struct SurfaceModifier: ViewModifier {
    let padding: CGFloat
    let radius: CGFloat

    init(padding: CGFloat, radius: CGFloat) {
        self.padding = padding
        self.radius = radius
    }

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: .rect(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            }
    }
}

/// The night panel: always dark, whatever the appearance, so it reads as a window onto the house at night.
/// Everything inside resolves its colours as in dark mode.
private struct NightSurfaceModifier: ViewModifier {
    let padding: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    init(padding: CGFloat) {
        self.padding = padding
    }

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                    .fill(LinearGradient(colors: [Night.top, Night.bottom], startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0 : 0.14), radius: 18, x: 0, y: 8)
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    func surface(padding: CGFloat = 16, radius: CGFloat = Radius.card) -> some View {
        modifier(SurfaceModifier(padding: padding, radius: radius))
    }

    func nightSurface(padding: CGFloat = 20) -> some View {
        modifier(NightSurfaceModifier(padding: padding))
    }

    /// Paints the page colour behind the status bar, for screens that hide the navigation bar.
    func statusBarScrim() -> some View {
        overlay(alignment: .top) {
            Color.clear
                .frame(height: 0)
                .background(Theme.page, ignoresSafeAreaEdges: .top)
        }
    }
}

/// A one-point line in the hairline colour.
struct Hairline: View {
    init() {}

    var body: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

// MARK: - Text pieces

/// A section's name, with an optional quiet note on the far side (under it at accessibility text sizes).
struct SectionLabel: View {
    let title: String
    let detail: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        layout {
            Text(title)
                .font(.title3.weight(.medium))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            if !typeSize.isAccessibilitySize {
                Spacer(minLength: 8)
            }
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A big page title, for the rooms that have no status headline.
struct RoomTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.largeTitle.weight(.medium))
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A short message box (warning or error): a neutral surface, the state's mark carries the colour.
struct NoticeView: View {
    let text: String
    let tone: StatusTone
    let radius: CGFloat

    init(text: String, tone: StatusTone = .warning, radius: CGFloat = 14) {
        self.text = text
        self.tone = tone
        self.radius = radius
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: tone.symbol)
                .font(.subheadline)
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.raised, in: .rect(cornerRadius: radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// "What you see is the last thing the PC sent": said in words, so nothing stale passes for live.
struct StaleNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Label {
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "clock.arrow.circlepath")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A figure with its name under it: the number is the content.
struct FigureView: View {
    let value: String
    let label: String
    /// The last value that arrived (the PC isn't answering); said by VoiceOver.
    let stale: Bool

    init(value: String, label: String, stale: Bool = false) {
        self.value = value
        self.label = label
        self.stale = stale
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.numericText())
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityValue(stale ? "آخر قيمة وصلت" : "")
    }
}

// MARK: - Buttons

/// The one filled button of a screen.
struct PrimaryButtonStyle: ButtonStyle {
    init() {}

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration)
    }
}

private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(configuration: ButtonStyleConfiguration) {
        self.configuration = configuration
    }

    var body: some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? Theme.primaryLabel : Theme.inkSecondary)
            .tint(isEnabled ? Theme.primaryLabel : Theme.inkSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(isEnabled ? Theme.primaryFill : Theme.raised, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// A quiet button: the raised neutral, primary text.
struct SecondaryButtonStyle: ButtonStyle {
    let fullWidth: Bool

    init(fullWidth: Bool = false) {
        self.fullWidth = fullWidth
    }

    func makeBody(configuration: Configuration) -> some View {
        SecondaryButtonBody(configuration: configuration, fullWidth: fullWidth)
    }
}

private struct SecondaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let fullWidth: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(configuration: ButtonStyleConfiguration, fullWidth: Bool) {
        self.configuration = configuration
        self.fullWidth = fullWidth
    }

    var body: some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(isEnabled ? Theme.ink : Theme.inkSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: fullWidth ? CGFloat.infinity : nil, minHeight: 48)
            .background(Theme.raised, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// Press feedback for cards and plates: a small scale down, only a dim with Reduce Motion.
struct PressableButtonStyle: ButtonStyle {
    init() {}

    func makeBody(configuration: Configuration) -> some View {
        PressableLabel(configuration: configuration)
    }
}

private struct PressableLabel: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(configuration: ButtonStyleConfiguration) {
        self.configuration = configuration
    }

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// A button that runs async work and shows a spinner (and an optional "busy" title) until it is done, so a tap never
/// looks dead and can't be sent twice.
struct AsyncActionButton: View {
    let title: String
    let busyTitle: String?
    let fullWidth: Bool
    let action: () async -> Void
    @State private var busy = false

    init(_ title: String, busyTitle: String? = nil, fullWidth: Bool = false, action: @escaping () async -> Void) {
        self.title = title
        self.busyTitle = busyTitle
        self.fullWidth = fullWidth
        self.action = action
    }

    var body: some View {
        Button {
            guard !busy else { return }
            busy = true
            Task {
                await action()
                busy = false
            }
        } label: {
            HStack(spacing: 8) {
                if busy {
                    ProgressView()
                }
                Text(busy ? (busyTitle ?? title) : title)
            }
        }
        .buttonStyle(SecondaryButtonStyle(fullWidth: fullWidth))
        .disabled(busy)
    }
}

// MARK: - Images and meters

/// The owner's app tile PNGs, with a hairline edge so their shape shows on a surface of the same colour.
struct AppIconImage: View {
    let name: String
    let size: CGFloat
    @Environment(\.colorScheme) private var colorScheme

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
                // Matches the corners already drawn into the PNGs (about 23.6 % of the side).
                RoundedRectangle(cornerRadius: size * 0.236, style: .circular)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0 : 0.06), radius: 3, x: 0, y: 1)
            .accessibilityHidden(true)
    }
}

/// How full a drive is. Fills from the reading start (the right).
struct CapacityMeter: View {
    let fraction: Double
    let tint: Color

    init(fraction: Double, tint: Color) {
        self.fraction = fraction
        self.tint = tint
    }

    var body: some View {
        let value = min(max(fraction, 0), 1)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.raised)
                Capsule()
                    .fill(tint)
                    .frame(width: value > 0 ? max(proxy.size.width * value, 6) : 0)
            }
        }
        .frame(height: 6)
        .animation(Motion.standard, value: value)
        .accessibilityHidden(true)
    }
}

// MARK: - Empty and failure states

/// A calm full-width state: a mark, a title, a line, and what to do.
struct EmptyStateView<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String?
    let actions: Actions

    init(symbol: String, title: String, message: String?, @ViewBuilder actions: () -> Actions) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.actions = actions()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Theme.inkSecondary)
                .frame(width: 56, height: 56)
                .background(Theme.raised, in: .rect(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let message {
                    Text(message)
                        .font(.body)
                        .foregroundStyle(Theme.inkSecondary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Couldn't load" that names the real cause: the phone's internet, the PC, or something else.
struct LoadFailureView: View {
    let error: APIError
    /// What did not load, e.g. "الأحداث".
    let what: String
    let retry: () async -> Void

    init(error: APIError, what: String, retry: @escaping () async -> Void) {
        self.error = error
        self.what = what
        self.retry = retry
    }

    var body: some View {
        EmptyStateView(symbol: symbol, title: title, message: message) {
            AsyncActionButton("جرّب مرة ثانية") {
                await retry()
            }
        }
    }

    private var symbol: String {
        switch error {
        case .offline: return "wifi.slash"
        case .unreachable: return "desktopcomputer"
        default: return "exclamationmark.triangle"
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
