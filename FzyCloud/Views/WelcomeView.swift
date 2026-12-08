import SwiftUI
import UIKit

/// Shown when the phone is not paired: how to pair, paste a link, or try the demo.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    /// The paste action only shows when the clipboard holds text: the system button is greyed out and dead otherwise.
    /// Reading `hasStrings` never triggers the paste prompt.
    @State private var canPaste = UIPasteboard.general.hasStrings

    /// Written out so the view never depends on a synthesized initializer (like BackupCard).
    init() {}

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                hero

                if let notice = model.welcomeNotice {
                    NoticeBanner(text: notice, tone: .warning)
                }

                PairingStepsCard()

                PairingStatusView(state: model.pairing)

                VStack(spacing: 8) {
                    if canPaste {
                        // The system paste button reads the clipboard without the "Allow Paste" prompt.
                        // Its title is the system's own ("لصق"), so this line says what to paste.
                        Text("عندك رابط الربط منسوخ؟ الصقه من هنا")
                            .font(.footnote)
                            .foregroundStyle(Color.secondaryText)
                            .multilineTextAlignment(.center)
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
                        Text("جرّب بالعرض التجريبي")
                            .font(.callout)
                            .frame(minHeight: 44)
                            .padding(.horizontal, 12)
                    }
                    .buttonStyle(.borderless)
                    .disabled(model.isPairing)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .animation(.smooth, value: model.pairing)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.groupedBackground)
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

    private var hero: some View {
        VStack(spacing: 14) {
            Image("BrandMark")
                .resizable()
                .scaledToFit()
                .accessibilityIgnoresInvertColors()
                .frame(width: 104, height: 104)
                .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
                .accessibilityHidden(true)
            Text("Fzy Cloud")
                .font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text("تطمّن على سحابة البيت من جوالك: الصور والملفات وكلمات السر والأوراق والنسخ الاحتياطي، كلها بنظرة وحدة.")
                .font(.body)
                .foregroundStyle(Color.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 48)
    }
}

private struct PairingStepsCard: View {
    private static let steps = [
        "افتح برنامج Fzy\u{00A0}Cloud على الكمبيوتر",
        "روح للإعدادات، قسم «تطبيق الآيفون»",
        "اضغط «اربط آيفون»",
        "امسح الرمز بكاميرا الآيفون، واضغط الرابط اللي يطلع على الشاشة"
    ].indexedTexts

    /// The number circles grow with Dynamic Type so the digit always fits.
    @ScaledMetric(relativeTo: .subheadline) private var badgeSize: CGFloat = 28

    init() {}

    var body: some View {
        Card(spacing: 16) {
            Text("اربط الجوال بالكمبيوتر")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(Self.steps) { step in
                HStack(alignment: .center, spacing: 14) {
                    Text(verbatim: String(step.id + 1))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: badgeSize, height: badgeSize)
                        .background(Color.accentColor, in: .circle)
                        .accessibilityHidden(true)
                    Text(step.text)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("الخطوة \(step.id + 1): \(step.text)")
            }
        }
    }
}

private struct PairingStatusView: View {
    let state: PairingState

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case .working:
            HStack(spacing: 10) {
                ProgressView()
                Text("جاري الربط…")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .transition(.opacity)
        case .failed(let message):
            NoticeBanner(text: message, tone: .bad)
                .transition(.opacity)
        }
    }
}

#Preview("الترحيب") {
    WelcomeView()
        .environment(AppModel(arguments: ["-demo", "-screen", "welcome"]))
        .environment(\.layoutDirection, .rightToLeft)
}
