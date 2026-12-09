import SwiftUI
import UIKit

// MARK: - Words and colours for app states

extension AppRunState {
    var dot: Color {
        switch self {
        case .running: return Palette.good
        case .partial: return Palette.warn
        case .stopped: return Palette.bad
        case .unknown: return Palette.idle
        }
    }

    var ink: Color {
        switch self {
        case .running: return Palette.inkGood
        case .partial: return Palette.inkWarn
        case .stopped: return Palette.inkBad
        case .unknown: return Palette.inkMuted
        }
    }
}

extension PCMode {
    /// System symbols: the custom set has no game controller, and the three should read as one family.
    var symbol: String {
        switch self {
        case .normal: return "globe"
        case .gaming: return "gamecontroller.fill"
        case .local: return "house.fill"
        }
    }

    var tint: Color {
        switch self {
        case .normal: return Color(uiColor: .systemBlue)
        case .gaming: return Color(uiColor: .systemPurple)
        case .local: return Color(uiColor: .systemTeal)
        }
    }

    /// The badge on Home when the PC is not in its normal mode.
    var badge: String {
        switch self {
        case .normal: return "الوضع العادي"
        case .gaming: return "وضع الألعاب"
        case .local: return "وضع «محلي فقط»"
        }
    }
}

extension ManagedApp {
    /// What the PC is doing with the app, or its last result, as a notice (nil = nothing to say).
    func opNotice(finishedHere: Bool) -> ControlNotice? {
        guard let op, !op.busy, let result = op.result else { return nil }
        let text = op.text.flatMap { $0.isEmpty ? nil : $0 }
        switch result {
        case .ok:
            // An old success is history, not news.
            guard finishedHere else { return nil }
            return ControlNotice(tone: .good, text: text ?? "تمت العملية")
        case .bad:
            return ControlNotice(tone: .bad, text: text ?? "ما نجحت آخر عملية على هذا التطبيق.")
        case .needsBackup:
            return ControlNotice(
                tone: .warning,
                text: text ?? "نسخة قواعد البيانات قديمة، فما بدأ التحديث.",
                needsBackup: true
            )
        }
    }
}

// MARK: - Sheet chrome

/// The top of a sheet: its title (and a line under it) and a "تم" capsule, like Settings.
struct SheetHeader: View {
    private let title: String
    private let subtitle: String?
    private let done: () -> Void

    init(_ title: String, subtitle: String? = nil, done: @escaping () -> Void) {
        self.title = title
        self.subtitle = subtitle
        self.done = done
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(Palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Button(action: done) {
                Text("تم")
                    .font(.headline)
                    .foregroundStyle(Palette.ctaInk)
                    .padding(.horizontal, 18)
                    .frame(minWidth: 64, minHeight: 44)
                    .background(Palette.cta, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(PressScale())
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 10)
        .background(Palette.canvas.opacity(0.94))
    }
}

extension View {
    /// The look every sheet of the app shares, and its environment (sheets get their own).
    func controlSheet(_ model: AppModel) -> some View {
        self
            .environment(model)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(34)
    }
}

/// Grey help text under a panel.
struct ControlFootnote: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(verbatim: text)
            .font(.footnote)
            .foregroundStyle(Palette.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
    }
}

// MARK: - App icons

/// The app's own tile for the four home apps; a quiet monogram tile for the rest.
struct ManagedAppIcon: View {
    private let app: ManagedApp
    private let size: CGFloat

    init(app: ManagedApp, size: CGFloat) {
        self.app = app
        self.size = size
    }

    var body: some View {
        if let cloudApp = app.cloudApp {
            TileIcon(name: cloudApp.imageName, size: size)
        } else {
            let shape = RoundedRectangle(cornerRadius: size * 0.236, style: .continuous)
            Text(verbatim: String(app.title.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
                .font(.system(size: size * 0.44, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.inkMuted)
                .frame(width: size, height: size)
                .background(Palette.well, in: shape)
                .overlay {
                    shape.strokeBorder(Palette.hairline, lineWidth: 0.5)
                }
                .accessibilityHidden(true)
        }
    }
}

/// A small "تحديث" capsule.
struct UpdateBadge: View {
    init() {}

    var body: some View {
        Text("تحديث")
            .font(.caption.weight(.bold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.accentColor, in: Capsule())
            .fixedSize()
    }
}

/// A coloured dot and the state's words.
struct RunStateLabel: View {
    private let state: AppRunState

    init(_ state: AppRunState) {
        self.state = state
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle()
                .fill(state.dot)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(state.caption)
                .font(.footnote.weight(.medium))
                .foregroundStyle(state.ink)
        }
    }
}

// MARK: - Work in progress

/// What the PC is doing now, over a thin bar that sweeps right to left, like the running backup.
struct WorkingStrip: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            WorkSweep()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Indeterminate progress. Constant motion, so linear. With Reduce Motion the bar stays put and only breathes.
private struct WorkSweep: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {}

    var body: some View {
        TimelineView(.animation) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            GeometryReader { proxy in
                let width = proxy.size.width
                let segment = width * 0.34
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.accentColor.opacity(0.18))
                    if reduceMotion {
                        Capsule()
                            .fill(Color.accentColor.opacity(0.45 + 0.35 * sin(seconds * 2.4)))
                    } else {
                        let progress = seconds.truncatingRemainder(dividingBy: 1.5) / 1.5
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: segment)
                            .offset(x: width - (width + segment) * progress)
                    }
                }
                .clipShape(Capsule())
            }
        }
        .frame(height: 4)
        // Plain left-to-right coordinates, so the sweep's direction is set by the numbers above (right to left).
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// A small spinner for rows and buttons.
struct InlineSpinner: View {
    init() {}

    var body: some View {
        ProgressView()
            .controlSize(.small)
            .accessibilityHidden(true)
    }
}
