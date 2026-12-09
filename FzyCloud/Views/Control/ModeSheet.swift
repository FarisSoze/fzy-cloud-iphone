import SwiftUI
import UIKit

/// "وضع الكمبيوتر": three choices, each with one line on what it does. A switch is confirmed, then Face ID.
struct ModeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var asking: PCMode?

    init() {}

    var body: some View {
        let current = model.currentMode
        let blocked = model.controlBlockedReason

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(PCMode.allCases) { mode in
                    ModeOption(
                        mode: mode,
                        selected: current == mode,
                        switching: model.modeSwitching == mode,
                        enabled: blocked == nil && model.modeSwitching == nil
                    ) {
                        guard current != mode else { return }
                        asking = mode
                    }
                }

                if let notice = model.modeNotice {
                    Notice(notice.text, tone: notice.tone)
                        .transition(
                            reduceMotion ? AnyTransition.opacity : AnyTransition.opacity.combined(with: .offset(y: -6))
                        )
                }
                if let blocked {
                    ControlFootnote(blocked)
                }
                ControlFootnote("اتصال هذا الجوال بالكمبيوتر يظل شغّال في كل الأوضاع، فتقدر ترجّعه من هنا وقت ما تبي.")
                    .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Palette.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            SheetHeader("وضع الكمبيوتر", subtitle: current.map { "الحين: \($0.title)" }) {
                dismiss()
            }
        }
        .animation(Motion.choose(Motion.indicator, reduceMotion: reduceMotion), value: current)
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: model.modeNotice)
        .confirmationDialog(
            asking?.question ?? "",
            isPresented: Binding(
                get: { asking != nil },
                set: { if !$0 { asking = nil } }
            ),
            titleVisibility: .visible,
            presenting: asking
        ) { mode in
            Button(mode.confirmTitle) {
                Task { await model.setMode(mode) }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { mode in
            Text(mode.explanation)
        }
    }
}

/// One mode as a card: a symbol, its name, what it does, and a tick when it is the current one.
private struct ModeOption: View {
    private let mode: PCMode
    private let selected: Bool
    private let switching: Bool
    private let enabled: Bool
    private let action: () -> Void
    @ScaledMetric(relativeTo: .title3) private var square: CGFloat = 44
    @Environment(\.colorScheme) private var colorScheme

    init(mode: PCMode, selected: Bool, switching: Bool, enabled: Bool, action: @escaping () -> Void) {
        self.mode = mode
        self.selected = selected
        self.switching = switching
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        Button(action: action) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: mode.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: min(square, 64), height: min(square, 64))
                    .background(mode.tint.gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(mode.title)
                        .font(.headline)
                        .foregroundStyle(Color.primary)
                    Text(mode.explanation)
                        .font(.subheadline)
                        .foregroundStyle(Palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                ZStack {
                    if switching {
                        InlineSpinner()
                    } else if selected {
                        FzyGlyph("Icon/Check", size: 13, relativeTo: .footnote)
                            .foregroundStyle(Color.white)
                            .frame(width: 26, height: 26)
                            .background(Color.accentColor, in: Circle())
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    } else {
                        Circle()
                            .strokeBorder(Palette.hairline, lineWidth: 1.5)
                            .frame(width: 26, height: 26)
                            .transition(.opacity)
                    }
                }
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                PanelBackground(cornerRadius: 24)
            }
            .overlay {
                shape.strokeBorder(Color.accentColor, lineWidth: selected ? 2 : 0)
                    .opacity(selected ? 1 : 0)
            }
            .contentShape(shape)
        }
        .buttonStyle(PressScale())
        .disabled(!enabled && !selected)
        .opacity(enabled || selected ? 1 : 0.6)
        .accessibilityLabel("\(mode.title)، \(mode.explanation)")
        .accessibilityValue(switching ? "يتحوّل…" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(selected ? "" : "يحوّل الكمبيوتر لهذا الوضع بعد التأكيد")
    }
}
