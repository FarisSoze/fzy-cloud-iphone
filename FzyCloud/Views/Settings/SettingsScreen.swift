import SwiftUI
import UIKit

/// الإعدادات (a sheet): this phone, the home screen's order, instant alerts through ntfy, the app's own background alerts, unpairing, about.
struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmUnpair = false
    @State private var showsHomeLayout = false

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                deviceSection
                homeSection
                ntfySection
                backgroundSection
                unpairSection
                about
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Palette.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            topBar
        }
        .sheet(isPresented: $showsHomeLayout) {
            HomeLayoutSheet()
        }
        .task {
            // Screenshots: the "layout" demo screen opens the order sheet over Settings.
            guard model.demoScreen == .layout else { return }
            try? await Task.sleep(for: .milliseconds(500))
            showsHomeLayout = true
        }
        // Stay open until the PC has answered the unpair request.
        .interactiveDismissDisabled(model.isUnpairing)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(alignment: .center) {
            Text("الإعدادات")
                .font(.title2.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            Button {
                dismiss()
            } label: {
                Text("تم")
                    .font(.headline)
                    .foregroundStyle(Palette.ctaInk)
                    .padding(.horizontal, 18)
                    .frame(minWidth: 64, minHeight: 44)
                    .background(model.isUnpairing ? Palette.idle : Palette.cta, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(PressScale())
            .disabled(model.isUnpairing)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 10)
        .background(Palette.canvas.opacity(0.94))
    }

    // MARK: This phone

    private var deviceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Panel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 14) {
                        FzyGlyph("Icon/Phone", size: 22, relativeTo: .title2)
                            .foregroundStyle(Color.white)
                            .frame(width: 52, height: 52)
                            .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.deviceName)
                                .font(.title3.weight(.bold))
                                .fixedSize(horizontal: false, vertical: true)
                            Text(model.isDemo ? "عرض تجريبي" : "مربوط بالكمبيوتر")
                                .font(.footnote)
                                .foregroundStyle(Palette.inkMuted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(18)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("اسم الجوال")
                    .accessibilityValue(model.deviceName)

                    Hairline().padding(.leading, 18)

                    SettingValueRow(title: "عنوان الكمبيوتر", value: model.serverDisplay)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)

                    if model.isDemo {
                        Hairline().padding(.leading, 18)
                        Text("هذا عرض تجريبي ببيانات وهمية، ما فيه اتصال بالكمبيوتر.")
                            .font(.footnote)
                            .foregroundStyle(Palette.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(18)
                    }
                }
            }
            Footnote("بهذا الاسم يطلع الجوال في برنامج الكمبيوتر (الإعدادات ← تطبيق الآيفون).")
        }
    }

    // MARK: ntfy

    private var ntfySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("التنبيهات الفورية")
            Panel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    // The ntfy app's own fields are in English, hence the English names in brackets.
                    if let server = model.ntfyServer {
                        CopyField(title: "الخادم (Server)", value: server)
                        Hairline().padding(.leading, 18)
                    }
                    if let user = model.ntfyUser {
                        CopyField(title: "المستخدم (Username)", value: user)
                        Hairline().padding(.leading, 18)
                        // Chosen on the PC and never sent to the phone, so there is nothing to copy: the row says
                        // where it is.
                        FieldText(title: "كلمة السر (Password)", value: "اللي اخترتها في برنامج الكمبيوتر", copyable: false)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                            .frame(minHeight: 60)
                        Hairline().padding(.leading, 18)
                    }
                    if let topic = model.ntfyTopic {
                        CopyField(title: "الموضوع (Topic)", value: topic)
                        Hairline().padding(.leading, 18)
                    }
                    if model.ntfyServer == nil {
                        Text("تطلع بيانات التنبيهات هنا بعد أول اتصال بالكمبيوتر.")
                            .font(.footnote)
                            .foregroundStyle(Palette.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(18)
                        Hairline().padding(.leading, 18)
                    }
                    Button {
                        AppLauncher.openNtfy()
                    } label: {
                        Label {
                            Text(model.ntfyInstalled ? "افتح تطبيق ntfy" : "نزّل ntfy من App Store")
                        } icon: {
                            FzyGlyph(model.ntfyInstalled ? "Icon/AlertsActive" : "Icon/DownloadApp", size: 17, relativeTo: .headline)
                        }
                    }
                    .buttonStyle(QuietCapsule(fullWidth: true))
                    .padding(16)
                }
            }

            SetupSteps()
        }
    }

    // MARK: Home screen

    private var homeSection: some View {
        let hidden = model.homeHidden.count
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeading("الرئيسية")
            Button {
                showsHomeLayout = true
            } label: {
                Panel(padding: 18) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("ترتيب الرئيسية")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color.primary)
                            Text(hidden == 0 ? "رتّب الأقسام وأخفِ اللي ما تبيه" : Self.hiddenText(hidden))
                                .font(.footnote)
                                .foregroundStyle(Palette.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        FzyGlyph("Icon/Forward", size: 13, relativeTo: .footnote)
                            .foregroundStyle(Palette.inkMuted)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityHint("يفتح ترتيب أقسام الرئيسية وإخفاءها")
        }
    }

    /// 1 قسم مخفي، 2 قسمين مخفيين، 3–10 أقسام مخفية (six sections at most).
    private static func hiddenText(_ count: Int) -> String {
        switch count {
        case 1: return "قسم مخفي"
        case 2: return "قسمين مخفيين"
        default: return "\(count) أقسام مخفية"
        }
    }

    // MARK: Background alerts

    private var backgroundSection: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeading("تنبيهات من التطبيق نفسه")
            Panel(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $model.backgroundAlertsEnabled) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("تنبيهات إضافية من التطبيق")
                                .font(.body.weight(.semibold))
                            Text("إذا فاتك تنبيه ntfy، التطبيق يشيّك بنفسه كل فترة وينبّهك")
                                .font(.footnote)
                                .foregroundStyle(Palette.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(Palette.good)
                    if model.notificationsDenied {
                        SettingsWarning(text: "الإشعارات مقفلة لتطبيق Fzy\u{00A0}Cloud. فعّلها من إعدادات الآيفون.")
                    }
                    if model.backgroundRefreshBlocked {
                        SettingsWarning(text: "«تحديث التطبيقات في الخلفية» مقفل لهذا التطبيق أو للجوال كله، فهذي التنبيهات ما بتشتغل. فعّله من إعدادات الآيفون.")
                    }
                }
            }
            Footnote("الآيفون هو اللي يقرر متى يشيّك التطبيق، فممكن تتأخر هذي التنبيهات أو ما توصل. الأساس تنبيهات ntfy.")
        }
    }

    // MARK: Unpair

    @ViewBuilder
    private var unpairSection: some View {
        if model.isDemo {
            Button {
                dismiss()
                model.leaveDemo()
            } label: {
                Label {
                    Text("ارجع لشاشة الربط")
                } icon: {
                    FzyGlyph("Icon/Back", size: 17, relativeTo: .headline)
                }
            }
            .buttonStyle(QuietCapsule(fullWidth: true))
        } else {
            Button {
                confirmUnpair = true
            } label: {
                HStack(spacing: 10) {
                    if model.isUnpairing {
                        ProgressView()
                    } else {
                        FzyGlyph("Icon/Unpair", size: 17, relativeTo: .headline)
                            .accessibilityHidden(true)
                    }
                    Text(model.isUnpairing ? "يفصل الجوال…" : "افصل هذا الجوال")
                }
            }
            .buttonStyle(DestructiveCapsule())
            .disabled(model.isUnpairing)
            .confirmationDialog(
                "تفصل هذا الجوال عن الكمبيوتر؟",
                isPresented: $confirmUnpair,
                titleVisibility: .visible
            ) {
                Button("افصل هذا الجوال", role: .destructive) {
                    Task { await model.unpair() }
                }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text("بينشال الجوال من قائمة الأجهزة على الكمبيوتر، وبتحتاج تربطه من جديد بالرمز.")
            }
        }
    }

    // MARK: About

    private var about: some View {
        VStack(spacing: 10) {
            Image("Icon/BrandMark")
                .resizable()
                .scaledToFit()
                .accessibilityIgnoresInvertColors()
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)
            Text("Fzy\u{00A0}Cloud للآيفون: تابع سحابة البيت من أي مكان.")
                .font(.footnote)
                .foregroundStyle(Palette.inkMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            SettingValueRow(title: "الإصدار", value: Self.appVersion)
                .fixedSize()
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String
        if let build, !build.isEmpty { return Fmt.ltr("\(version) (\(build))") }
        return Fmt.ltr(version)
    }
}

// MARK: - Parts

/// Grey help text under a panel.
private struct Footnote: View {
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

/// A name and its value on the far side (under it at accessibility sizes). One VoiceOver stop.
private struct SettingValueRow: View {
    private let title: String
    private let value: String
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(value)
                        .foregroundStyle(Palette.inkMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 8) {
                    Text(title)
                    Spacer(minLength: 8)
                    Text(value)
                        .foregroundStyle(Palette.inkMuted)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .font(.body)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// The three steps to set up ntfy, as numbered rows. The English menu names are the ntfy app's own.
private struct SetupSteps: View {
    // "ثم" between the English menu names: an arrow between Latin words would point the wrong way here.
    private static let steps = [
        "في برنامج الكمبيوتر: الإعدادات ← تنبيهات الجوال، اختر كلمة سر واضغط «جهّز».",
        "في ntfy: افتح Settings ثم Users ثم Add user، الصق الخادم والمستخدم واكتب كلمة السر نفسها.",
        "ارجع واضغط +، الصق الموضوع، فعّل Use another server والصق الخادم، ثم اضغط Subscribe."
    ].indexedTexts

    @ScaledMetric(relativeTo: .footnote) private var badge: CGFloat = 24

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("طريقة التجهيز")
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            ForEach(Self.steps) { step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: String(step.id + 1))
                        .font(.footnote.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.primary)
                        .frame(width: min(badge, 40), height: min(badge, 40))
                        .background(Color.primary.opacity(0.08), in: Circle())
                        .accessibilityHidden(true)
                    Text(verbatim: step.text)
                        .font(.footnote)
                        .foregroundStyle(Palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("الخطوة \(step.id + 1): \(step.text)")
            }
            Text(verbatim: "لما تضغط على أي تنبيه، يفتح لك Fzy\u{00A0}Cloud على صفحة الأحداث.")
                .font(.footnote)
                .foregroundStyle(Palette.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
    }
}

/// A short warning under a setting, with a way to the app's page in the iPhone Settings.
private struct SettingsWarning: View {
    private let text: String

    init(text: String) {
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Notice(text, tone: .warning)
            Button("افتح إعدادات الآيفون") {
                AppLauncher.openSystemSettings()
            }
            .buttonStyle(QuietCapsule())
        }
    }
}

/// A small grey name over its value. A value to paste into ntfy is full colour, selectable and laid out left to right;
/// otherwise (the password row) a grey line that says where the value is. One VoiceOver stop.
private struct FieldText: View {
    private let title: String
    private let value: String
    private let copyable: Bool

    init(title: String, value: String, copyable: Bool) {
        self.title = title
        self.value = value
        self.copyable = copyable
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(Palette.inkMuted)
            // Wraps instead of shrinking or cutting at large text sizes.
            if copyable {
                // The raw value (no invisible direction marks), so selecting and copying it gives exactly this text.
                Text(verbatim: value)
                    .font(.body.monospaced())
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            } else {
                Text(verbatim: value)
                    .font(.body)
                    .foregroundStyle(Palette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// A name and value with a "انسخ" capsule beside them (44 pt target); under the value at accessibility sizes.
/// The capsule's symbol morphs to a tick for 1.6 s after a copy.
private struct CopyField: View {
    private let title: String
    private let value: String
    @State private var copied = false
    @State private var copyCount = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    FieldText(title: title, value: value, copyable: true)
                    copyButton
                }
            } else {
                HStack(spacing: 10) {
                    FieldText(title: title, value: value, copyable: true)
                    copyButton
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .sensoryFeedback(.impact(weight: .light), trigger: copyCount)
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = value
            copied = true
            copyCount += 1
            AccessibilityNotification.Announcement("تم نسخ \(title)").post()
            let current = copyCount
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                if current == copyCount { copied = false }
            }
        } label: {
            Label {
                Text(copied ? "تم" : "انسخ")
            } icon: {
                FzyGlyph(copied ? "Icon/Check" : "Icon/Copy", size: 15, relativeTo: .subheadline)
            }
            .labelStyle(.titleAndIcon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(copied ? Palette.inkGood : Color.primary)
            .contentTransition(.opacity)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.primary.opacity(0.07), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale(scale: 0.95))
        .animation(Motion.out(0.2), value: copied)
        .accessibilityLabel(copied ? "تم النسخ" : "انسخ \(title)")
    }
}
