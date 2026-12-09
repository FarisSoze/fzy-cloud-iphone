import SwiftUI
import UIKit

/// Shown when the phone is not paired. The mark and the promise, the path to pair (scan the code on the PC with the
/// iPhone camera), and a tray at the bottom with the paste button and the demo.
///
/// First-run moment, so it may enter with care: the mark leads (rise, slight scale), the words follow 70 ms later,
/// the path 130 ms later; one gesture, under 0.7 s. The tray never animates: its buttons work from the first frame.
/// With Reduce Motion everything simply fades in together.
struct WelcomeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The paste action only shows when the clipboard holds text: the system button is greyed out and dead otherwise.
    /// Reading `hasStrings` never triggers the paste prompt.
    @State private var canPaste = UIPasteboard.general.hasStrings
    @State private var shown = false

    init() {}

    var body: some View {
        ScrollView {
            VStack(spacing: 30) {
                hero

                if let notice = model.welcomeNotice {
                    Notice(notice, tone: .warning)
                }

                PairingPath()
                    .modifier(Entrance(shown: shown, delay: 0.13, rise: 10, scale: 1, reduceMotion: reduceMotion))

                if case .failed(let message) = model.pairing {
                    Notice(message, tone: .bad)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 40)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .top) {
            StatusBarScrim()
        }
        .background {
            GlowBackdrop(tint: Color.accentColor)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            tray
        }
        .animation(Motion.choose(Motion.out(0.3), reduceMotion: reduceMotion), value: model.pairing)
        .task {
            shown = true
        }
        // Progress and failures are shown inline here, so VoiceOver hears them too.
        .onChange(of: model.pairing) { _, state in
            switch state {
            case .working:
                AccessibilityNotification.Announcement("جاري الربط").post()
            case .failed(let message):
                AccessibilityNotification.Announcement(message).post()
            case .idle:
                break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
            canPaste = UIPasteboard.general.hasStrings
        }
        .onChange(of: scenePhase) { _, phase in
            // Something may have been copied in another app.
            if phase == .active { canPaste = UIPasteboard.general.hasStrings }
        }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 16) {
            Image("Icon/BrandMark")
                .resizable()
                .scaledToFit()
                .accessibilityIgnoresInvertColors()
                .frame(width: 112, height: 112)
                .shadow(color: Color.accentColor.opacity(0.35), radius: 24, x: 0, y: 12)
                .accessibilityHidden(true)
                .modifier(Entrance(shown: shown, delay: 0, rise: 16, scale: 0.94, reduceMotion: reduceMotion))

            VStack(spacing: 10) {
                Text("Fzy Cloud")
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text("تطمّن على سحابة البيت من جوالك: الصور والملفات وكلمات السر والأوراق والنسخ الاحتياطي، كلها بنظرة وحدة.")
                    .font(.body)
                    .foregroundStyle(Palette.inkMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .modifier(Entrance(shown: shown, delay: 0.07, rise: 12, scale: 1, reduceMotion: reduceMotion))
        }
    }

    // MARK: Tray

    private var tray: some View {
        VStack(spacing: 10) {
            if model.isPairing {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("جاري الربط…")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            } else if canPaste {
                // The system paste button reads the clipboard without the "Allow Paste" prompt.
                // Its title is the system's own ("لصق"), so this line says what to paste.
                Text("عندك رابط الربط منسوخ؟ الصقه من هنا")
                    .font(.footnote)
                    .foregroundStyle(Palette.inkMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PasteButton(payloadType: String.self) { strings in
                    Task { @MainActor in
                        model.clearPairingError()
                        model.pasteLink(strings.first ?? "")
                    }
                }
                .labelStyle(.titleAndIcon)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .disabled(model.isPairing)
            }

            Button {
                model.enterDemo()
            } label: {
                Label {
                    Text("جرّب بالعرض التجريبي")
                } icon: {
                    FzyGlyph("Icon/Demo", size: 16, relativeTo: .callout)
                }
                .font(.callout.weight(.semibold))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .disabled(model.isPairing)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background {
            Rectangle()
                .fill(.regularMaterial)
                .overlay(alignment: .top) {
                    Hairline()
                }
                .ignoresSafeArea()
        }
    }
}

/// The way to pair, as a path: numbered stations joined by a line, read top to bottom.
private struct PairingPath: View {
    private static let steps = [
        "افتح برنامج Fzy\u{00A0}Cloud على الكمبيوتر",
        "روح للإعدادات، قسم «تطبيق الآيفون»",
        "اضغط «اربط آيفون»",
        "امسح الرمز بكاميرا الآيفون، واضغط الرابط اللي يطلع على الشاشة"
    ].indexedTexts

    @ScaledMetric(relativeTo: .subheadline) private var node: CGFloat = 30

    init() {}

    var body: some View {
        let nodeSize = min(node, 52)

        Panel(padding: 22) {
            VStack(alignment: .leading, spacing: 4) {
                Text("اربط الجوال بالكمبيوتر")
                    .font(.title3.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text("مرة وحدة بس، وبعدها يتابع لحاله.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkMuted)
                    .padding(.bottom, 14)

                ForEach(Self.steps) { step in
                    let last = step.id == Self.steps.count - 1
                    HStack(alignment: .top, spacing: 14) {
                        VStack(spacing: 0) {
                            Text(verbatim: String(step.id + 1))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(Palette.ctaInk)
                                .frame(width: nodeSize, height: nodeSize)
                                .background(Palette.cta, in: Circle())
                            Rectangle()
                                .fill(last ? Color.clear : Palette.hairline)
                                .frame(width: 1.5)
                                .frame(maxHeight: .infinity)
                        }
                        .frame(width: nodeSize)
                        .accessibilityHidden(true)

                        Text(step.text)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, max((nodeSize - 22) / 2, 0))
                            .padding(.bottom, last ? 0 : 22)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("الخطوة \(step.id + 1): \(step.text)")
                }
            }
        }
    }
}

/// One element's part in the welcome entrance: fade, rise and (for the lead) a slight scale, on a spring with no bounce.
/// With Reduce Motion: opacity only, no delay, so everything appears together.
private struct Entrance: ViewModifier {
    let shown: Bool
    let delay: Double
    let rise: CGFloat
    let scale: CGFloat
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : rise)
            .scaleEffect(shown || reduceMotion ? 1 : scale)
            .animation(
                reduceMotion
                    ? Animation.easeOut(duration: 0.25)
                    : Animation.spring(duration: 0.6, bounce: 0).delay(delay),
                value: shown
            )
    }
}
