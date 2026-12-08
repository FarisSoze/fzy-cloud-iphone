import SwiftUI
import UIKit

/// Settings, as a sheet over Home: the connection, the ntfy alerts with their three steps, the app's own background
/// alerts, unpairing and the version.
struct SettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmUnpair = false

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                connectionGroup
                    .padding(.top, 24)
                alertsGroup
                    .padding(.top, 32)
                backgroundGroup
                    .padding(.top, 32)
                unpairGroup
                    .padding(.top, 32)
                aboutGroup
                    .padding(.top, 32)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .background(Theme.page)
        .presentationBackground(Theme.page)
        .presentationDragIndicator(.visible)
        // Stay open until the PC has answered the unpair request.
        .interactiveDismissDisabled(model.isUnpairing)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("الإعدادات")
                .font(.title2.weight(.medium))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button {
                dismiss()
            } label: {
                Text("تم")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(model.isUnpairing ? Theme.inkSecondary : Theme.accentText)
                    .padding(.horizontal, 12)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(model.isUnpairing)
        }
        .padding(.top, 20)
    }

    // MARK: Groups

    private var connectionGroup: some View {
        SettingsGroup(title: "الاتصال", footer: "بهذا الاسم يطلع الجوال في برنامج الكمبيوتر (الإعدادات ← تطبيق الآيفون).") {
            PlainRow(title: "عنوان الكمبيوتر", value: model.serverDisplay)
            Hairline()
            PlainRow(title: "اسم الجوال", value: model.deviceName)
            if model.isDemo {
                Hairline()
                Text("هذا عرض تجريبي ببيانات وهمية، ما فيه اتصال بالكمبيوتر.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var alertsGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroup(title: "التنبيهات", footer: nil) {
                // The ntfy app's own fields are in English, hence the English names in brackets.
                if let server = model.ntfyServer {
                    CopyRow(title: "الخادم (Server)", value: server)
                    Hairline()
                }
                if let user = model.ntfyUser {
                    CopyRow(title: "المستخدم (Username)", value: user)
                    Hairline()
                    // Chosen on the PC and never sent to the phone, so there is nothing to copy: the row says where it is.
                    FieldText(title: "كلمة السر (Password)", value: "اللي اخترتها في برنامج الكمبيوتر", copyable: false)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Hairline()
                }
                if let topic = model.ntfyTopic {
                    CopyRow(title: "الموضوع (Topic)", value: topic)
                    Hairline()
                }
                if model.ntfyServer == nil {
                    Text("تطلع بيانات التنبيهات هنا بعد أول اتصال بالكمبيوتر.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Hairline()
                }
                Button {
                    AppLauncher.openNtfy()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: model.ntfyInstalled ? "bell.badge" : "arrow.down.app")
                            .foregroundStyle(Theme.accentText)
                            .accessibilityHidden(true)
                        Text(model.ntfyInstalled ? "افتح تطبيق ntfy" : "نزّل ntfy من App Store")
                            .foregroundStyle(Theme.accentText)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.up.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.inkMuted)
                            .accessibilityHidden(true)
                    }
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }

            NtfySteps()
                .padding(.top, 16)
        }
    }

    private var backgroundGroup: some View {
        @Bindable var model = model
        return SettingsGroup(
            title: nil,
            footer: "الآيفون هو اللي يقرر متى يشيّك التطبيق، فممكن تتأخر هذي التنبيهات أو ما توصل. الأساس تنبيهات ntfy."
        ) {
            Toggle(isOn: $model.backgroundAlertsEnabled) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("تنبيهات إضافية من التطبيق")
                        .font(.body)
                        .foregroundStyle(Theme.ink)
                    Text("إذا فاتك تنبيه ntfy، التطبيق يشيّك بنفسه كل فترة وينبّهك")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Theme.accent)
            if model.notificationsDenied {
                Hairline()
                SettingsNote(text: "الإشعارات مقفلة لتطبيق Fzy\u{00A0}Cloud. فعّلها من إعدادات الآيفون.")
            }
            if model.backgroundRefreshBlocked {
                Hairline()
                SettingsNote(text: "«تحديث التطبيقات في الخلفية» مقفل لهذا التطبيق أو للجوال كله، فهذي التنبيهات ما بتشتغل. فعّله من إعدادات الآيفون.")
            }
        }
    }

    @ViewBuilder
    private var unpairGroup: some View {
        if model.isDemo {
            Button("ارجع لشاشة الربط") {
                dismiss()
                model.leaveDemo()
            }
            .buttonStyle(SecondaryButtonStyle(fullWidth: true))
        } else {
            Button(role: .destructive) {
                confirmUnpair = true
            } label: {
                HStack(spacing: 8) {
                    if model.isUnpairing {
                        ProgressView()
                    }
                    Text(model.isUnpairing ? "يفصل الجوال…" : "افصل هذا الجوال")
                        .foregroundStyle(Theme.badText)
                }
            }
            .buttonStyle(SecondaryButtonStyle(fullWidth: true))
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

    private var aboutGroup: some View {
        SettingsGroup(title: "عن التطبيق", footer: "Fzy\u{00A0}Cloud للآيفون: تابع سحابة البيت من أي مكان.") {
            PlainRow(title: "الإصدار", value: Self.appVersion)
        }
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String
        if let build, !build.isEmpty { return Fmt.ltr("\(version) (\(build))") }
        return Fmt.ltr(version)
    }
}

/// A titled card of rows with a note under it.
private struct SettingsGroup<Content: View>: View {
    let title: String?
    let footer: String?
    let content: Content

    init(title: String?, footer: String?, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.inkSecondary)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 14) {
                content
            }
            .surface()
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// How to subscribe in ntfy, as numbered steps (the menu names are ntfy's own, in English).
private struct NtfySteps: View {
    private static let steps = [
        "في برنامج الكمبيوتر: الإعدادات ← تنبيهات الجوال، اختر كلمة سر واضغط «جهّز».",
        // "ثم" between the English menu names: an arrow between Latin words would point the wrong way here.
        "في ntfy: افتح Settings ثم Users ثم Add user، الصق الخادم والمستخدم واكتب كلمة السر نفسها.",
        "ارجع واضغط +، الصق الموضوع، فعّل Use another server والصق الخادم، ثم اضغط Subscribe."
    ].indexedTexts

    @ScaledMetric(relativeTo: .footnote) private var numberWidth: CGFloat = 20

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Self.steps) { step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: "\(step.id + 1)")
                        .font(.footnote.weight(.medium).monospacedDigit())
                        .foregroundStyle(Theme.inkSecondary)
                        .frame(width: numberWidth, alignment: .leading)
                        .accessibilityHidden(true)
                    Text(step.text)
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSecondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("الخطوة \(step.id + 1): \(step.text)")
            }
            Text("لما تضغط على أي تنبيه، يفتح لك Fzy\u{00A0}Cloud على صفحة الأحداث.")
                .font(.footnote)
                .foregroundStyle(Theme.inkSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A short warning under a setting, with a way to the app's page in the iPhone Settings.
private struct SettingsNote: View {
    let text: String

    init(text: String) {
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.warn)
            }
            Button {
                AppLauncher.openSystemSettings()
            } label: {
                Text("افتح إعدادات الآيفون")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accentText)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

/// A small grey name over its value. One VoiceOver stop: the name, then the value.
private struct FieldText: View {
    let title: String
    let value: String
    /// A value to paste into ntfy: full colour, selectable, laid out left to right. Otherwise (the password row) a grey
    /// line that says where the value is.
    let copyable: Bool

    init(title: String, value: String, copyable: Bool) {
        self.title = title
        self.value = value
        self.copyable = copyable
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(Theme.inkSecondary)
            if copyable {
                // The raw value (no invisible direction marks), so selecting and copying it gives exactly this text.
                Text(value)
                    .font(.body.monospaced())
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            } else {
                Text(value)
                    .font(.body)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// A name and value with a small "انسخ" key beside them (44 pt target). At accessibility text sizes the key moves under
/// the value, so the value keeps the whole width.
private struct CopyRow: View {
    let title: String
    let value: String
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
                VStack(alignment: .leading, spacing: 8) {
                    FieldText(title: title, value: value, copyable: true)
                    copyButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 8) {
                    FieldText(title: title, value: value, copyable: true)
                    Spacer(minLength: 8)
                    copyButton
                }
            }
        }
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
            Label(copied ? "تم" : "انسخ", systemImage: copied ? "checkmark" : "doc.on.doc")
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.ink)
                .contentTransition(.symbolEffect(.replace))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.raised, in: .rect(cornerRadius: 10, style: .continuous))
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(copied ? "تم النسخ" : "انسخ \(title)")
    }
}

#Preview("الإعدادات") {
    SettingsSheet()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
