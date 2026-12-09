import SwiftUI
import UIKit

/// Shown when the phone is not paired: what the app is, the four steps to pair it, paste a link, or try the demo.
struct WelcomeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The paste action only shows when the clipboard holds text: the system button is greyed out and dead otherwise.
    /// Reading `hasStrings` never triggers the paste prompt.
    @State private var canPaste = UIPasteboard.general.hasStrings

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                NightWindow()
                    .padding(.top, 12)

                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: "Fzy Cloud")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.inkSecondary)
                    Text("تطمّن على سحابة البيت من جوالك")
                        .font(.largeTitle.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("الصور والملفات وكلمات السر والأوراق والنسخ الاحتياطي، كلها بنظرة وحدة.")
                        .font(.body)
                        .foregroundStyle(Theme.inkSecondary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 32)

                if let notice = model.welcomeNotice {
                    NoticeView(text: notice, tone: .warning)
                        .padding(.top, 24)
                }

                PairingSteps()
                    .padding(.top, 32)

                PairingStatus(state: model.pairing)
                    .padding(.top, 16)

                VStack(alignment: .leading, spacing: 12) {
                    if canPaste {
                        // The system paste button reads the clipboard without the "Allow Paste" prompt.
                        // Its title is the system's own ("لصق"), so this line says what to paste.
                        Text("عندك رابط الربط منسوخ؟ الصقه من هنا")
                            .font(.footnote)
                            .foregroundStyle(Theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        PasteButton(payloadType: String.self) { strings in
                            Task { @MainActor in
                                model.clearPairingError()
                                model.pasteLink(strings.first ?? "")
                            }
                        }
                        .labelStyle(.titleAndIcon)
                        .buttonBorderShape(.roundedRectangle(radius: Radius.control))
                        .controlSize(.large)
                        .disabled(model.isPairing)
                    }

                    Button("جرّب بالعرض التجريبي") {
                        model.enterDemo()
                    }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                    .disabled(model.isPairing)
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .animation(Motion.adaptive(reduceMotion), value: model.pairing)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.page)
        .statusBarScrim()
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
}

/// The welcome's bright element: the house at night, the brand mark at the centre of the 24-hour dial it will watch.
private struct NightWindow: View {
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 200

    init() {}

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            NightDial(now: timeline.date)
                .overlay {
                    Image("Icon/BrandMark")
                        .resizable()
                        .scaledToFit()
                        .accessibilityIgnoresInvertColors()
                        .frame(width: 64, height: 64)
                        .shadow(color: Color.black.opacity(0.35), radius: 10, x: 0, y: 4)
                }
        }
        .frame(width: min(side, 240), height: min(side, 240))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .nightSurface(padding: 24)
        .accessibilityHidden(true)
    }
}

/// Four steps on a line, numbered, from the PC to the phone's camera.
private struct PairingSteps: View {
    private static let steps = [
        "افتح برنامج Fzy\u{00A0}Cloud على الكمبيوتر",
        "روح للإعدادات، قسم «تطبيق الآيفون»",
        "اضغط «اربط آيفون»",
        "امسح الرمز بكاميرا الآيفون، واضغط الرابط اللي يطلع على الشاشة"
    ].indexedTexts

    /// The number keys grow with Dynamic Type so the digit always fits.
    @ScaledMetric(relativeTo: .subheadline) private var keySize: CGFloat = 28

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("اربط الجوال بالكمبيوتر")
                .font(.title3.weight(.medium))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Self.steps) { step in
                    let isLast = step.id == Self.steps.count - 1
                    HStack(alignment: .top, spacing: 14) {
                        Text(verbatim: String(step.id + 1))
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(Theme.ink)
                            .frame(width: keySize, height: keySize)
                            .background(Theme.surface, in: .rect(cornerRadius: 8, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Theme.hairline, lineWidth: 1)
                            }
                            .accessibilityHidden(true)
                        Text(step.text)
                            .font(.body)
                            .foregroundStyle(Theme.ink)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.bottom, isLast ? 0 : 20)
                    .background(alignment: .topLeading) {
                        // The line from one step to the next.
                        if !isLast {
                            Rectangle()
                                .fill(Theme.hairline)
                                .frame(width: 1)
                                .padding(.top, keySize + 4)
                                .padding(.bottom, 4)
                                .padding(.leading, keySize / 2 - 0.5)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("الخطوة \(step.id + 1): \(step.text)")
                }
            }
        }
    }
}

private struct PairingStatus: View {
    let state: PairingState

    init(state: PairingState) {
        self.state = state
    }

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case .working:
            HStack(spacing: 10) {
                ProgressView()
                Text("جاري الربط…")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
            .transition(.opacity)
        case .failed(let message):
            NoticeView(text: message, tone: .bad)
                .transition(.opacity)
        }
    }
}

#Preview("الترحيب") {
    WelcomeScreen()
        .environment(AppModel(arguments: ["-demo", "-screen", "welcome"]))
        .environment(\.layoutDirection, .rightToLeft)
}
