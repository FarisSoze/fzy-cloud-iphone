import SwiftUI
import UIKit

/// "التحكم" on Home: the PC's mode, Immich's photo processing, and every app the PC runs.
struct ControlSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {}

    var body: some View {
        let mode = model.currentMode
        let paused = model.photosPausedShown
        let blocked = model.controlBlockedReason
        let updates = model.updatesCount

        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("التحكم")

            Panel(padding: 0) {
                VStack(spacing: 0) {
                    Button {
                        model.homeSheet = .mode
                    } label: {
                        ControlRow(
                            symbol: .system(mode?.symbol ?? "desktopcomputer"),
                            tint: mode?.tint ?? Color(uiColor: .systemIndigo),
                            title: "وضع الكمبيوتر",
                            detail: mode?.explanation,
                            value: mode?.title ?? "—"
                        )
                    }
                    .buttonStyle(PressScale(scale: 0.98))
                    .accessibilityLabel("وضع الكمبيوتر")
                    .accessibilityValue(mode?.title ?? "مو معروف")
                    .accessibilityHint("يفتح الأوضاع: عادي، ألعاب، محلي فقط")

                    Hairline().padding(.leading, 62)

                    PhotosSwitch(paused: paused, pending: model.photosPending != nil, blocked: blocked != nil) { pause in
                        Task { await model.setPhotosPaused(pause) }
                    }

                    Hairline().padding(.leading, 62)

                    Button {
                        model.homeSheet = .apps
                    } label: {
                        ControlRow(
                            symbol: .asset("Icon/Updates"),
                            tint: Color(uiColor: .systemOrange),
                            title: "كل التطبيقات",
                            detail: "الحالة والتحديثات وإعادة التشغيل",
                            value: updates > 0
                                ? Fmt.counted(updates, one: "تحديث واحد", two: "تحديثين", few: "تحديثات", many: "تحديث")
                                : "ما فيه تحديثات"
                        )
                    }
                    .buttonStyle(PressScale(scale: 0.98))
                    .accessibilityLabel("كل التطبيقات")
                    .accessibilityValue(updates > 0
                        ? Fmt.counted(updates, one: "تحديث واحد", two: "تحديثين", few: "تحديثات", many: "تحديث")
                        : "ما فيه تحديثات")
                }
            }

            if let notice = model.photosNotice {
                Notice(notice.text, tone: notice.tone)
                    .transition(.opacity)
            }
            if let blocked {
                ControlFootnote(blocked)
            }
        }
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: model.photosNotice)
        .sensoryFeedback(.success, trigger: model.controlSuccessCount)
        .sensoryFeedback(.warning, trigger: model.controlWarningCount)
    }
}

/// A row's symbol: one of the app's own glyphs, or a system symbol.
enum ControlSymbol: Equatable {
    case asset(String)
    case system(String)
}

/// A symbol in a small coloured square, the name with a line under it, the value on the far side and a chevron.
/// At accessibility sizes the value goes under the name.
struct ControlRow: View {
    private let symbol: ControlSymbol
    private let tint: Color
    private let title: String
    private let detail: String?
    private let value: String
    @ScaledMetric(relativeTo: .body) private var square: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var typeSize

    init(symbol: ControlSymbol, tint: Color, title: String, detail: String?, value: String) {
        self.symbol = symbol
        self.tint = tint
        self.title = title
        self.detail = detail
        self.value = value
    }

    var body: some View {
        let large = typeSize.isAccessibilitySize

        HStack(alignment: large ? .top : .center, spacing: 14) {
            ControlSquare(symbol: symbol, tint: tint, side: min(square, 48))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(Color.primary)
                if large {
                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                }
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !large {
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.inkMuted)
                    .multilineTextAlignment(.trailing)
                    .contentTransition(.opacity)
            }
            FzyGlyph("Icon/Forward", size: 13, relativeTo: .footnote)
                .foregroundStyle(Palette.inkMuted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

/// A white symbol on a small coloured square (the style of the PC's rows on Home).
struct ControlSquare: View {
    private let symbol: ControlSymbol
    private let tint: Color
    private let side: CGFloat

    init(symbol: ControlSymbol, tint: Color, side: CGFloat) {
        self.symbol = symbol
        self.tint = tint
        self.side = side
    }

    var body: some View {
        Group {
            switch symbol {
            case .asset(let name):
                FzyGlyph(name, size: 17, relativeTo: .subheadline)
            case .system(let name):
                Image(systemName: name)
                    .font(.subheadline.weight(.semibold))
            }
        }
        .foregroundStyle(Color.white)
        .frame(width: side, height: side)
        .background(tint.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// "معالجة الصور" on/off. On = Immich prepares new photos in the background; off = paused.
private struct PhotosSwitch: View {
    private let paused: Bool
    private let pending: Bool
    private let blocked: Bool
    private let onChange: (Bool) -> Void
    @ScaledMetric(relativeTo: .body) private var square: CGFloat = 30

    init(paused: Bool, pending: Bool, blocked: Bool, onChange: @escaping (Bool) -> Void) {
        self.paused = paused
        self.pending = pending
        self.blocked = blocked
        self.onChange = onChange
    }

    var body: some View {
        let running = Binding<Bool>(
            get: { !paused },
            set: { on in onChange(!on) }
        )

        HStack(alignment: .center, spacing: 14) {
            ControlSquare(
                symbol: .asset(paused ? "Icon/StatusPaused" : "Icon/NewMedia"),
                tint: paused ? Palette.idle : Color(uiColor: .systemPink),
                side: min(square, 48)
            )
            Toggle(isOn: running) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("معالجة الصور")
                        .font(.body)
                    Text(paused
                         ? "موقفة: الصور تنرفع وتنحفظ عادي، بس تجهيزها (الوجوه والبحث) ينتظر لين تشغّلها."
                         : "Immich يجهّز الصور الجديدة في الخلفية: المصغّرات والوجوه والبحث. وقّفها إذا تبي الكمبيوتر أخف.")
                        .font(.footnote)
                        .foregroundStyle(Palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }
            }
            .tint(Palette.good)
            .disabled(pending || blocked)
            .accessibilityHint("يطلب Face ID قبل التغيير")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .frame(minHeight: 56)
    }
}

/// Under the orb on Home, only when it matters: the PC is not in its normal mode, or photo processing is paused.
struct ModeBadges: View {
    @Environment(AppModel.self) private var model

    init() {}

    var body: some View {
        let mode = model.status == nil ? nil : model.currentMode
        let unusualMode = mode.flatMap { $0 == .normal ? nil : $0 }
        let paused = model.status?.photosPaused == true

        if unusualMode != nil || paused {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { badges(mode: unusualMode, paused: paused) }
                VStack(alignment: .leading, spacing: 8) { badges(mode: unusualMode, paused: paused) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private func badges(mode: PCMode?, paused: Bool) -> some View {
        if let mode {
            Button {
                model.homeSheet = .mode
            } label: {
                BadgeCapsule(symbol: .system(mode.symbol), text: mode.badge, tint: mode.tint)
            }
            .buttonStyle(PressScale(scale: 0.95))
            .accessibilityLabel("الكمبيوتر على \(mode.badge)")
            .accessibilityHint("يفتح الأوضاع")
        }
        if paused {
            BadgeCapsule(symbol: .asset("Icon/StatusPaused"), text: "معالجة الصور موقفة", tint: Palette.idle)
        }
    }
}

private struct BadgeCapsule: View {
    private let symbol: ControlSymbol
    private let text: String
    private let tint: Color

    init(symbol: ControlSymbol, text: String, tint: Color) {
        self.symbol = symbol
        self.text = text
        self.tint = tint
    }

    var body: some View {
        HStack(spacing: 7) {
            Group {
                switch symbol {
                case .asset(let name):
                    FzyGlyph(name, size: 13, relativeTo: .footnote)
                case .system(let name):
                    Image(systemName: name)
                        .font(.footnote.weight(.semibold))
                }
            }
            .foregroundStyle(tint)
            .accessibilityHidden(true)
            Text(text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 34)
        .background(.regularMaterial, in: Capsule())
        .overlay {
            Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
