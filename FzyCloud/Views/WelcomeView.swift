import SwiftUI
import UIKit

/// Shown when the phone is not paired: how to pair, paste a link, or try the demo.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model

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
                    // The system paste button reads the clipboard without the "Allow Paste" prompt.
                    // Its title is the system's own ("لصق"), so this line says what to paste.
                    Text("عندك رابط الربط منسوخ؟ الصقه من هنا")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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
    }

    private var hero: some View {
        VStack(spacing: 14) {
            Image("BrandMark")
                .resizable()
                .scaledToFit()
                .frame(width: 104, height: 104)
                .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
                .accessibilityHidden(true)
            Text("Fzy Cloud")
                .font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text("تطمّن على سحابة البيت من جوالك: الصور والملفات وكلمات السر والنسخ الاحتياطي، كلها بنظرة وحدة.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 48)
    }
}

private struct PairingStepsCard: View {
    private static let steps = [
        "افتح برنامج Fzy Cloud على الكمبيوتر",
        "روح للإعدادات",
        "اضغط «اربط آيفون»",
        "امسح الرمز بكاميرا الآيفون"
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
                    .foregroundStyle(.secondary)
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
