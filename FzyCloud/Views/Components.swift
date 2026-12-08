import SwiftUI
import UIKit

// MARK: - Colours

extension Color {
    // System colours: each has its own light, dark and Increase Contrast variants.
    static let statusGreen = Color(uiColor: .systemGreen)
    static let statusAmber = Color(uiColor: .systemOrange)
    static let statusRed = Color(uiColor: .systemRed)
    /// Amber for words, not dots: #FF9F0A in dark mode, a deeper #C93400 in light mode so it stays readable on white.
    static let statusAmberText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1, green: 159 / 255, blue: 10 / 255, alpha: 1)
            : UIColor(red: 201 / 255, green: 52 / 255, blue: 0, alpha: 1)
    })
    /// Grey for secondary words (times, sizes, footers) that stays readable: #6C6C70 in light mode (5.2:1 on white,
    /// 4.7:1 on the grouped background), #545458 with Increase Contrast, the system's secondary label in dark mode.
    /// Icons keep `.secondary`.
    static let secondaryText = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor.secondaryLabel.resolvedColor(with: traits)
        }
        return traits.accessibilityContrast == .high
            ? UIColor(red: 84 / 255, green: 84 / 255, blue: 88 / 255, alpha: 1)
            : UIColor(red: 108 / 255, green: 108 / 255, blue: 112 / 255, alpha: 1)
    })
    static let groupedBackground = Color(uiColor: .systemGroupedBackground)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
}

/// The overall feeling of a status: drives dot colours.
enum StatusTone: Equatable, Sendable {
    case good, warning, bad, neutral

    var color: Color {
        switch self {
        case .good: return .statusGreen
        case .warning: return .statusAmber
        case .bad: return .statusRed
        case .neutral: return Color(uiColor: .systemGray)
        }
    }
}

// MARK: - Building blocks

enum CardStyle {
    /// Card corners: 22, and 26 on iOS 26 to match the system's own list sections there.
    static var radius: CGFloat {
        if #available(iOS 26, *) {
            return 26
        } else {
            return 22
        }
    }
}

/// Rounded card on the grouped background (continuous corners, `CardStyle.radius`).
struct Card<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    init(spacing: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBackground, in: .rect(cornerRadius: CardStyle.radius, style: .continuous))
    }
}

struct SectionTitle: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.title3.weight(.semibold))
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Small coloured status dot with a soft halo. Decorative: the text next to it carries the meaning.
struct StatusDot: View {
    var color: Color
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .background(
                Circle()
                    .fill(color.opacity(0.22))
                    .frame(width: size * 2, height: size * 2)
            )
            .frame(width: size * 2, height: size * 2)
            .accessibilityHidden(true)
    }
}

/// Icon, title and a value on the far side; the value moves under the title at accessibility text sizes.
struct InfoRow: View {
    let symbol: String
    let title: String
    let value: String
    var valueColor: Color = Color.secondaryText
    /// Grows with Dynamic Type so a big symbol never spills into the title.
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth: CGFloat = 22
    @Environment(\.dynamicTypeSize) private var typeSize

    init(symbol: String, title: String, value: String, valueColor: Color = Color.secondaryText) {
        self.symbol = symbol
        self.title = title
        self.value = value
        self.valueColor = valueColor
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Label {
                        Text(title)
                    } icon: {
                        Image(systemName: symbol)
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(valueColor)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: symbol)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.subheadline)
                    Spacer(minLength: 8)
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(valueColor)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A Form or List row: title, and its value on the far side in the readable secondary grey.
struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(Color.secondaryText)
        } label: {
            Text(title)
        }
        // One VoiceOver stop: the name, then the value (an address or a time alone is a poor label).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// A quiet message box (warning or error).
struct NoticeBanner: View {
    let text: String
    var tone: StatusTone = .warning

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: tone == .bad ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(tone.color.opacity(0.12), in: .rect(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Gentle press feedback for card-like buttons. With Reduce Motion it only dims, no scaling.
struct PressableButtonStyle: ButtonStyle {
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
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(
                reduceMotion ? Animation.easeOut(duration: 0.12) : Animation.spring(duration: 0.25, bounce: 0.15),
                value: configuration.isPressed
            )
    }
}

/// The square tile PNGs with a hairline edge, so their shape still shows on a card of the same colour.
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
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.08), radius: 6, y: 3)
            .accessibilityHidden(true)
    }
}

/// "Couldn't load" screen that names the real cause: the phone's internet, the PC, or something else.
struct LoadFailureView: View {
    let error: APIError
    /// What did not load, e.g. "الأحداث".
    let what: String
    let retry: () async -> Void
    @State private var retrying = false

    init(error: APIError, what: String, retry: @escaping () async -> Void) {
        self.error = error
        self.what = what
        self.retry = retry
    }

    var body: some View {
        ContentUnavailableView {
            switch error {
            case .offline:
                Label("الجوال مو متصل بالإنترنت", systemImage: "wifi.slash")
            case .unreachable:
                Label("الكمبيوتر ما يرد", systemImage: "desktopcomputer")
            default:
                Label("ما قدرت أجيب \(what)", systemImage: "exclamationmark.triangle")
            }
        } description: {
            switch error {
            case .offline:
                Text("تأكد من الواي فاي أو بيانات الجوال وجرّب مرة ثانية.")
            case .unreachable:
                Text("ممكن يكون طافي أو على وضع الألعاب. تأكد إنه شغّال ومتصل بالإنترنت.")
            default:
                Text(error.message)
            }
        } actions: {
            Button {
                guard !retrying else { return }
                retrying = true
                Task {
                    await retry()
                    retrying = false
                }
            } label: {
                HStack(spacing: 8) {
                    if retrying {
                        ProgressView()
                    }
                    Text("جرّب مرة ثانية")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(retrying)
        }
    }
}

extension View {
    /// Capsule buttons on iOS 26 (like the system's own), softly rounded rectangles before it.
    @ViewBuilder
    func cardButtonShape() -> some View {
        if #available(iOS 26, *) {
            buttonBorderShape(.capsule)
        } else {
            buttonBorderShape(.roundedRectangle(radius: 14))
        }
    }
}
