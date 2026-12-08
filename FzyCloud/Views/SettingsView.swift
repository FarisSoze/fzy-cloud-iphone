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
            LabeledContent("الخادم", value: model.serverDisplay)
            LabeledContent("اسم الجهاز", value: model.deviceName)
            if model.isDemo {
                Text("هذا عرض تجريبي ببيانات وهمية، ما فيه اتصال بالكمبيوتر.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("الاتصال")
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
            }
            if let topic = model.ntfyTopic {
                CopyRow(title: "الموضوع (Topic)", value: topic)
            }
            if model.ntfyServer == nil {
                Text("تطلع بيانات التنبيهات هنا بعد أول اتصال بالكمبيوتر.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
        } footer: {
            Text("التنبيهات الفورية توصلك عن طريق تطبيق ntfy المجاني. ثبّته وأضف فيه البيانات اللي فوق، ولما تضغط على أي تنبيه يفتح لك Fzy Cloud على صفحة الأحداث.")
        }
    }

    private var backgroundSection: some View {
        @Bindable var model = model
        return Section {
            Toggle(isOn: $model.backgroundAlertsEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("تنبيهات احتياطية من التطبيق")
                    Text("لو فاتك تنبيه من ntfy، التطبيق يشيّك بنفسه بين فترة وفترة")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if model.notificationsDenied {
                SettingsNote(text: "الإشعارات مقفلة لتطبيق Fzy Cloud. فعّلها من إعدادات الآيفون.")
            }
            if model.backgroundRefreshBlocked {
                SettingsNote(text: "«تحديث التطبيقات في الخلفية» مقفل لهذا التطبيق أو للجوال كله، فهذي التنبيهات ما بتشتغل. فعّله من إعدادات الآيفون.")
            }
        } footer: {
            Text("iOS هو اللي يقرر متى يشغّل التحديث بالخلفية، فممكن تتأخر هذي التنبيهات أو ما توصل. الاعتماد الأساسي على ntfy.")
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
            LabeledContent("الإصدار", value: Self.appVersion)
        } header: {
            Text("عن التطبيق")
        } footer: {
            Text("Fzy Cloud للآيفون: تابع سحابة البيت من أي مكان.")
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
                    .foregroundStyle(.secondary)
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

/// A label + value with a copy button (44 pt target).
private struct CopyRow: View {
    let title: String
    let value: String
    @State private var copied = false
    @State private var copyCount = 0

    init(title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                // The raw value (no invisible direction marks), so selecting and copying it gives exactly this text.
                // Wraps instead of shrinking or cutting at large text sizes.
                Text(value)
                    .font(.body.monospaced())
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            }
            Spacer(minLength: 8)
            Button {
                UIPasteboard.general.string = value
                copied = true
                copyCount += 1
                let current = copyCount
                Task {
                    try? await Task.sleep(for: .seconds(1.6))
                    if current == copyCount { copied = false }
                }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.body.weight(.medium))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(copied ? "تم النسخ" : "انسخ \(title)")
        }
        .sensoryFeedback(.impact(weight: .light), trigger: copyCount)
    }
}

#Preview("الإعدادات") {
    SettingsView()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
