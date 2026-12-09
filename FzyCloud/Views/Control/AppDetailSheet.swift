import SwiftUI
import UIKit

/// One app: its state and version, an update with what's new, and "حدّث" / "أعد التشغيل" / "افتح".
/// While the PC updates or restarts it, the progress shows live (the model polls `/v1/apps`).
struct AppDetailSheet: View {
    private let ref: AppRef
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmForce = false

    init(ref: AppRef) {
        self.ref = ref
    }

    var body: some View {
        let app = model.managedApp(for: ref)

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let app {
                    DetailHero(app: app)
                    work(app)
                    if app.update {
                        UpdatePanel(app: app, blocked: actionsBlocked(app)) {
                            Task { await model.updateApp(app.project) }
                        }
                    }
                    actions(app)
                    if !app.containers.isEmpty {
                        PartsPanel(containers: app.containers)
                    }
                } else {
                    placeholder
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .animation(Motion.choose(Motion.out(0.3), reduceMotion: reduceMotion), value: app?.op)
            .animation(Motion.choose(Motion.out(0.3), reduceMotion: reduceMotion), value: app?.update)
            .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: notice(for: app))
        }
        .background(Palette.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            SheetHeader(app?.displayName ?? ref.cloudApp?.title ?? "التطبيق", subtitle: app?.productName ?? ref.cloudApp?.appName) {
                dismiss()
            }
        }
        .refreshable { await model.loadApps() }
        .task { await model.loadApps() }
        .confirmationDialog(
            "تحدّث بدون نسخة جديدة؟",
            isPresented: $confirmForce,
            titleVisibility: .visible
        ) {
            Button("حدّث على أي حال", role: .destructive) {
                guard let project = app?.project else { return }
                Task { await model.updateApp(project, force: true) }
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("آخر نسخة لقواعد البيانات قديمة. إذا خرب شي أثناء التحديث، ممكن تضيع التغييرات اللي صارت بعدها (صور أُضيفت، كلمات سر، أوراق). الأضمن تنسخ أول.")
        }
    }

    // MARK: Parts

    /// Before `/v1/apps` has answered (or when it couldn't).
    @ViewBuilder
    private var placeholder: some View {
        if let error = model.appsError {
            LoadFailure(error: error, what: "تفاصيل التطبيق") {
                await model.loadApps()
            }
        } else if model.appsLoaded {
            Notice("الكمبيوتر ما أرسل تفاصيل هذا التطبيق.", tone: .neutral)
        } else {
            HStack(spacing: 10) {
                ProgressView()
                Text("يجيب التفاصيل…")
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkMuted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
            .accessibilityElement(children: .combine)
        }
        if let cloudApp = ref.cloudApp {
            openButton(cloudApp)
        }
    }

    /// What the PC is doing with the app now, or how the last request went.
    @ViewBuilder
    private func work(_ app: ManagedApp) -> some View {
        if app.isBusy {
            WorkingStrip(app.op?.text.flatMap { $0.isEmpty ? nil : $0 } ?? "يشتغل…")
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.opacity.combined(with: .offset(y: -6)))
        } else if let notice = notice(for: app) {
            VStack(alignment: .leading, spacing: 10) {
                Notice(notice.text, tone: notice.tone)
                if notice.needsBackup {
                    Button {
                        Task { await model.backUpBeforeUpdate(app.project) }
                    } label: {
                        HStack(spacing: 10) {
                            if model.backupStarting {
                                ProgressView()
                            } else {
                                FzyGlyph("Icon/BackupNow", size: 17, relativeTo: .headline)
                                    .accessibilityHidden(true)
                            }
                            Text("انسخ الآن")
                        }
                    }
                    .buttonStyle(QuietCapsule(fullWidth: true))
                    .disabled(model.backupStarting || model.isBackupRunning || model.controlBlockedReason != nil)

                    Button("حدّث على أي حال") {
                        confirmForce = true
                    }
                    .buttonStyle(DestructiveCapsule())
                    .disabled(actionsBlocked(app))
                    .accessibilityHint("يحدّث بدون نسخة جديدة لقواعد البيانات، بعد التأكيد")
                }
            }
            .transition(.opacity)
        }
    }

    private func notice(for app: ManagedApp?) -> ControlNotice? {
        guard let app else { return nil }
        return model.appNotices[app.project] ?? app.opNotice(finishedHere: model.finishedHere.contains(app.project))
    }

    private func actionsBlocked(_ app: ManagedApp) -> Bool {
        app.isBusy || model.appRequests[app.project] != nil || model.controlBlockedReason != nil
    }

    @ViewBuilder
    private func actions(_ app: ManagedApp) -> some View {
        let pending = model.appRequests[app.project]

        VStack(spacing: 10) {
            Button {
                Task { await model.restartApp(app.project) }
            } label: {
                HStack(spacing: 10) {
                    if pending == .restart {
                        ProgressView()
                    } else {
                        FzyGlyph("Icon/Retry", size: 17, relativeTo: .headline)
                            .accessibilityHidden(true)
                    }
                    Text("أعد التشغيل")
                }
            }
            .buttonStyle(QuietCapsule(fullWidth: true))
            .disabled(actionsBlocked(app))
            .accessibilityHint("يوقف التطبيق ويشغّله من جديد، بعد Face ID")

            if let cloudApp = app.cloudApp {
                openButton(cloudApp)
            }

            if let reason = model.controlBlockedReason {
                ControlFootnote(reason)
            }
        }
    }

    private func openButton(_ cloudApp: CloudApp) -> some View {
        Button {
            AppLauncher.open(cloudApp, web: model.webURL(for: cloudApp))
        } label: {
            HStack(spacing: 10) {
                FzyGlyph("Icon/OpenApp", size: 17, relativeTo: .headline)
                    .accessibilityHidden(true)
                Text("افتح")
            }
        }
        .buttonStyle(QuietCapsule(fullWidth: true))
        .accessibilityLabel("افتح \(cloudApp.title)")
        .accessibilityHint(
            model.installedApps.contains(cloudApp)
                ? "يفتح تطبيق \(cloudApp.appName)"
                : (model.webURL(for: cloudApp) != nil ? "يفتح الموقع في Safari" : "يفتح صفحة التطبيق في App Store")
        )
    }
}

// MARK: - Hero

/// The app's tile, its state and its version.
private struct DetailHero: View {
    private let app: ManagedApp
    @Environment(\.dynamicTypeSize) private var typeSize

    init(app: ManagedApp) {
        self.app = app
    }

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 16) {
                    if !typeSize.isAccessibilitySize {
                        ManagedAppIcon(app: app, size: 64)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(app.displayName)
                            .font(.title2.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                        RunStateLabel(app.state)
                    }
                    Spacer(minLength: 0)
                    if app.update {
                        UpdateBadge()
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                Hairline()

                HStack(alignment: .top, spacing: 14) {
                    Fact(symbol: "Icon/Archive", title: "النسخة", value: app.version.map { Fmt.ltr($0) } ?? "—")
                    Fact(
                        symbol: "Icon/Updates",
                        title: "التحديثات",
                        value: app.update ? "فيه تحديث جاهز" : "على آخر نسخة",
                        valueInk: app.update ? Color.accentColor : Color.primary
                    )
                }
            }
        }
    }
}

// MARK: - Update

/// "تحديث متوفر": from which version to which, what's new in each release, and "حدّث".
private struct UpdatePanel: View {
    private let app: ManagedApp
    private let blocked: Bool
    private let onUpdate: () -> Void
    @Environment(AppModel.self) private var model

    init(app: ManagedApp, blocked: Bool, onUpdate: @escaping () -> Void) {
        self.app = app
        self.blocked = blocked
        self.onUpdate = onUpdate
    }

    var body: some View {
        let releases = Array((app.notes?.releases ?? []).prefix(6))
        let current = app.notes?.current ?? app.version

        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("تحديث متوفر")
            Panel {
                VStack(alignment: .leading, spacing: 18) {
                    if current != nil || app.latestTag != nil {
                        VersionStep(from: current, to: app.latestTag)
                    }

                    if releases.isEmpty {
                        Text("ما وصلت ملاحظات لهذا التحديث.")
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkMuted)
                    } else {
                        ForEach(releases) { release in
                            Hairline()
                            ReleaseBlock(release: release)
                        }
                    }

                    Button(action: onUpdate) {
                        HStack(spacing: 10) {
                            if model.appRequests[app.project] == .update {
                                ProgressView()
                            } else {
                                FzyGlyph("Icon/Updates", size: 17, relativeTo: .headline)
                                    .accessibilityHidden(true)
                            }
                            Text("حدّث")
                        }
                    }
                    .buttonStyle(ProminentCapsule())
                    .disabled(blocked)
                    .accessibilityLabel("حدّث \(app.displayName)")
                    .accessibilityHint("يطلب Face ID، وبعدها يحدّث الكمبيوتر التطبيق. ممكن يوقف دقايق.")
                }
            }
        }
    }
}

/// "v1.2.3 ← v1.3.0", each in its own left-to-right isolate.
private struct VersionStep: View {
    private let from: String?
    private let to: String?

    init(from: String?, to: String?) {
        self.from = from
        self.to = to
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 14) { facts }
            VStack(alignment: .leading, spacing: 14) { facts }
        }
    }

    @ViewBuilder
    private var facts: some View {
        Fact(symbol: "Icon/Archive", title: "النسخة الحالية", value: from.map { Fmt.ltr($0) } ?? "—")
        Fact(symbol: "Icon/NewMedia", title: "النسخة الجديدة", value: to.map { Fmt.ltr($0) } ?? "—", valueInk: Color.accentColor)
    }
}

/// One release: its tag and date, the notes as plain text (folded after a few lines), and its page.
private struct ReleaseBlock: View {
    private let release: AppRelease
    @State private var expanded = false

    init(release: AppRelease) {
        self.release = release
    }

    private var isLong: Bool {
        release.text.count > 360 || release.text.filter { $0 == "\n" }.count > 6
    }

    var body: some View {
        let arabic = ReleaseText.isArabic(release.text)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: Fmt.ltr(release.tag))
                    .font(.headline.monospacedDigit())
                if let date = release.date {
                    Text(Fmt.shortDate(date))
                        .font(.footnote)
                        .foregroundStyle(Palette.inkMuted)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            if !release.text.isEmpty {
                Text(verbatim: release.text)
                    .font(.subheadline)
                    .foregroundStyle(Color.primary)
                    .lineSpacing(3)
                    .lineLimit(expanded || !isLong ? nil : 7)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    // English notes read left to right.
                    .environment(\.layoutDirection, arabic ? .rightToLeft : .leftToRight)
                    .textSelection(.enabled)
            }

            HStack(spacing: 10) {
                if isLong {
                    Button(expanded ? "اعرض أقل" : "اعرض الكل") {
                        expanded.toggle()
                    }
                    .buttonStyle(QuietCapsule())
                }
                if let url = release.url {
                    Link(destination: url) {
                        Label {
                            Text("صفحة الإصدار")
                        } icon: {
                            FzyGlyph("Icon/Browser", size: 15, relativeTo: .subheadline)
                        }
                    }
                    .buttonStyle(QuietCapsule())
                    .accessibilityHint("يفتح صفحة الإصدار في Safari")
                }
            }
        }
    }
}

// MARK: - Parts

/// The containers behind the app (the technical details, last on the page).
private struct PartsPanel: View {
    private let containers: [AppContainer]

    init(containers: [AppContainer]) {
        self.containers = containers
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(
                "تفاصيل تقنية",
                note: nil
            )
            Panel(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(containers) { container in
                        if container.id != containers.first?.id {
                            Hairline().padding(.leading, 18)
                        }
                        PartRow(container: container)
                    }
                }
            }
            ControlFootnote(
                "التطبيق يشتغل على "
                    + Fmt.counted(containers.count, one: "حاوية وحدة", two: "حاويتين", few: "حاويات", many: "حاوية")
                    + " في Docker."
            )
        }
    }
}

private struct PartRow: View {
    private let container: AppContainer

    init(container: AppContainer) {
        self.container = container
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle()
                .fill(container.state.dot)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: container.name)
                    .font(.subheadline.monospaced())
                    .fixedSize(horizontal: false, vertical: true)
                if let status = container.status, !status.isEmpty {
                    Text(verbatim: status)
                        .font(.footnote)
                        .foregroundStyle(Palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .frame(maxWidth: .infinity, alignment: .leading)
            if container.update {
                UpdateBadge()
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(minHeight: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(container.name)
        .accessibilityValue(
            [container.state.caption, container.status, container.update ? "فيه تحديث" : nil]
                .compactMap { $0 }
                .joined(separator: "، ")
        )
    }
}
