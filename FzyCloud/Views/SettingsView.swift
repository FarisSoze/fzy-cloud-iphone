import SwiftUI
import UIKit

/// الإعدادات (sheet from Home): connection, ntfy alerts, background alerts, unpair, about.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmUnpair = false

    init() {}

    var body: some View {
        NavigationStack {
            Form {
                connectionSection
                ntfySection
                backgroundSection
                unpairSection
                aboutSection
            }
            .navigationTitle("الإعدادات")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                        .disabled(model.isUnpairing)
                }
            }
            // Stay open until the PC has answered the unpair request.
            .interactiveDismissDisabled(model.isUnpairing)
        }
    }

    // MARK: Sections

    private var connectionSection: some View {
        Section {
            ValueRow(title: "عنوان الكمبيوتر", value: model.serverDisplay)
            ValueRow(title: "اسم الجوال", value: model.deviceName)
            if model.isDemo {
                Text("هذا عرض تجريبي ببيانات وهمية، ما فيه اتصال بالكمبيوتر.")
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
            }
        } header: {
            Text("الاتصال")
                .foregroundStyle(Color.secondaryText)
        } footer: {
            Text("بهذا الاسم يطلع الجوال في برنامج الكمبيوتر (الإعدادات ← تطبيق الآيفون).")
                .foregroundStyle(Color.secondaryText)
        }
    }

    private var ntfySection: some View {
        Section {
            // The ntfy app's own fields are in English, hence the English names in brackets.
            if let server = model.ntfyServer {
                CopyRow(title: "الخادم (Server)", value: server)
            }
            if let user = model.ntfyUser {
                CopyRow(title: "المستخدم (Username)", value: user)
                // Chosen on the PC and never sent to the phone, so there is nothing to copy: the row says where it is,
                // in the same small-name-over-value layout as the rows around it.
                FieldRow(title: "كلمة السر (Password)", value: "اللي اخترتها في برنامج الكمبيوتر")
            }
            if let topic = model.ntfyTopic {
                CopyRow(title: "الموضوع (Topic)", value: topic)
            }
            if model.ntfyServer == nil {
                Text("تطلع بيانات التنبيهات هنا بعد أول اتصال بالكمبيوتر.")
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
            }
            Button {
                AppLauncher.openNtfy()
            } label: {
                Label(
                    model.ntfyInstalled ? "افتح تطبيق ntfy" : "نزّل ntfy من App Store",
                    systemImage: model.ntfyInstalled ? "bell.badge" : "arrow.down.app"
                )
            }
        } header: {
            Text("التنبيهات")
                .foregroundStyle(Color.secondaryText)
        } footer: {
            // "ثم" between the English menu names: an arrow between Latin words would point the wrong way here.
            Text(verbatim: """
            1. في برنامج الكمبيوتر: الإعدادات ← تنبيهات الجوال، اختر كلمة سر واضغط «جهّز».
            2. في ntfy: افتح Settings ثم Users ثم Add user، الصق الخادم والمستخدم واكتب كلمة السر نفسها.
            3. ارجع واضغط +، الصق الموضوع، فعّل Use another server والصق الخادم، ثم اضغط Subscribe.
            لما تضغط على أي تنبيه، يفتح لك Fzy\u{00A0}Cloud على صفحة الأحداث.
            """)
                .foregroundStyle(Color.secondaryText)
        }
    }

    private var backgroundSection: some View {
        @Bindable var model = model
        return Section {
            Toggle(isOn: $model.backgroundAlertsEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("تنبيهات إضافية من التطبيق")
                    Text("إذا فاتك تنبيه ntfy، التطبيق يشيّك بنفسه كل فترة وينبّهك")
                        .font(.footnote)
                        .foregroundStyle(Color.secondaryText)
                }
            }
            if model.notificationsDenied {
                SettingsNote(text: "الإشعارات مقفلة لتطبيق Fzy\u{00A0}Cloud. فعّلها من إعدادات الآيفون.")
            }
            if model.backgroundRefreshBlocked {
                SettingsNote(text: "«تحديث التطبيقات في الخلفية» مقفل لهذا التطبيق أو للجوال كله، فهذي التنبيهات ما بتشتغل. فعّله من إعدادات الآيفون.")
            }
        } footer: {
            Text("الآيفون هو اللي يقرر متى يشيّك التطبيق، فممكن تتأخر هذي التنبيهات أو ما توصل. الأساس تنبيهات ntfy.")
                .foregroundStyle(Color.secondaryText)
        }
    }

    private var unpairSection: some View {
        Section {
            if model.isDemo {
                Button("ارجع لشاشة الربط") {
                    dismiss()
                    model.leaveDemo()
                }
            } else {
                Button(role: .destructive) {
                    confirmUnpair = true
                } label: {
                    HStack(spacing: 8) {
                        Text(model.isUnpairing ? "يفصل الجوال…" : "افصل هذا الجوال")
                        if model.isUnpairing {
                            Spacer(minLength: 8)
                            ProgressView()
                        }
                    }
                }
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
    }

    private var aboutSection: some View {
        Section {
            ValueRow(title: "الإصدار", value: Self.appVersion)
        } header: {
            Text("عن التطبيق")
                .foregroundStyle(Color.secondaryText)
        } footer: {
            Text("Fzy\u{00A0}Cloud للآيفون: تابع سحابة البيت من أي مكان.")
                .foregroundStyle(Color.secondaryText)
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
                    .foregroundStyle(Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.statusAmber)
            }
            Button("افتح إعدادات الآيفون") {
                AppLauncher.openSystemSettings()
            }
            .font(.footnote.weight(.semibold))
        }
    }
}

/// A small grey name over its value: the text of every row in the alerts card. The rows with "انسخ" and the password
/// row share it, so the four keep one even rhythm. One VoiceOver stop: the name, then the value.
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
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(Color.secondaryText)
            // Wraps instead of shrinking or cutting at large text sizes.
            if copyable {
                // The raw value (no invisible direction marks), so selecting and copying it gives exactly this text.
                Text(value)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            } else {
                Text(value)
                    .font(.body)
                    .foregroundStyle(Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// A name and a value with nothing to copy (the ntfy password): the same text as the rows with "انسخ", no button.
private struct FieldRow: View {
    let title: String
    let value: String

    init(title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        FieldText(title: title, value: value, copyable: false)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A name and value with a small "انسخ" capsule beside them (44 pt target). At accessibility text sizes the capsule
/// moves under the value, so the value keeps the whole width (like InfoRow and the backup rows).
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
                    fieldText
                    copyButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 8) {
                    fieldText
                    Spacer(minLength: 8)
                    copyButton
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: copyCount)
    }

    private var fieldText: some View {
        FieldText(title: title, value: value, copyable: true)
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
                .font(.subheadline.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.12), in: .capsule)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(copied ? "تم النسخ" : "انسخ \(title)")
    }
}

#Preview("الإعدادات") {
    SettingsView()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
