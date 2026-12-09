import SwiftUI
import UIKit

/// "كل التطبيقات": every app the PC runs (not only the four tiles), which ones have an update, and "افحص التحديثات".
struct AllAppsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var detail: AppRef?

    init() {}

    var body: some View {
        let apps = model.managedApps
        let updates = apps.filter(\.update).count

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if !apps.isEmpty {
                    summary(count: apps.count, updates: updates)
                    list(apps)
                } else if let error = model.appsError {
                    LoadFailure(error: error, what: "التطبيقات") {
                        await model.loadApps()
                    }
                } else if model.appsLoaded {
                    EmptyState(
                        symbol: "Icon/Empty",
                        title: "ما فيه تطبيقات",
                        message: "الكمبيوتر ما أرسل أي تطبيق."
                    )
                } else {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("يجيب التطبيقات…")
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: model.appsChecking)
            .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: model.appsNotice)
        }
        .background(Palette.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            SheetHeader("كل التطبيقات", subtitle: subtitle(count: apps.count)) {
                dismiss()
            }
        }
        .refreshable { await model.loadApps() }
        .task { await model.loadApps() }
        .sheet(item: $detail) { ref in
            AppDetailSheet(ref: ref)
                .controlSheet(model)
        }
    }

    private func subtitle(count: Int) -> String? {
        guard count > 0 else { return nil }
        return Fmt.counted(count, one: "تطبيق واحد", two: "تطبيقين", few: "تطبيقات", many: "تطبيق") + " على الكمبيوتر"
    }

    // MARK: Parts

    @ViewBuilder
    private func summary(count: Int, updates: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if updates > 0 {
                Notice(
                    Fmt.counted(updates, one: "تطبيق واحد عليه تحديث", two: "تطبيقين عليهم تحديث", few: "تطبيقات عليها تحديث", many: "تطبيق عليه تحديث")
                        + ". افتح التطبيق وشوف وش الجديد قبل ما تحدّث.",
                    tone: .neutral
                )
            }

            Button {
                Task { await model.checkUpdates() }
            } label: {
                HStack(spacing: 10) {
                    if model.appsChecking {
                        ProgressView()
                    } else {
                        FzyGlyph("Icon/Retry", size: 17, relativeTo: .headline)
                            .accessibilityHidden(true)
                    }
                    Text(model.appsChecking ? "يفحص التحديثات…" : "افحص التحديثات")
                        .contentTransition(.opacity)
                }
            }
            .buttonStyle(QuietCapsule(fullWidth: true))
            .disabled(model.appsChecking || model.controlBlockedReason != nil)
            .accessibilityHint("يدوّر الكمبيوتر على نسخ جديدة. ياخذ تقريباً دقيقة.")

            if let checked = model.appsCheckedAt, !model.appsChecking {
                ControlFootnote("آخر فحص \(Fmt.relative(checked))")
            }
            if let notice = model.appsNotice {
                Notice(notice, tone: .bad)
                    .transition(.opacity)
            }
            if let reason = model.controlBlockedReason {
                ControlFootnote(reason)
            }
        }
    }

    private func list(_ apps: [ManagedApp]) -> some View {
        Panel(padding: 0) {
            VStack(spacing: 0) {
                ForEach(apps) { app in
                    if app.id != apps.first?.id {
                        Hairline().padding(.leading, 76)
                    }
                    Button {
                        detail = AppRef(cloudApp: app.cloudApp, project: app.project)
                    } label: {
                        AppListRow(app: app)
                    }
                    .buttonStyle(PressScale(scale: 0.98))
                    .accessibilityLabel(app.displayName)
                    .accessibilityValue(spoken(app))
                    .accessibilityHint("يفتح التفاصيل والتحكم")
                }
            }
        }
    }

    private func spoken(_ app: ManagedApp) -> String {
        var parts: [String] = []
        if app.isBusy {
            parts.append(app.op?.text ?? "يشتغل")
        } else {
            parts.append(app.state.caption)
        }
        if app.update { parts.append("فيه تحديث") }
        if let version = app.version { parts.append("النسخة \(version)") }
        return parts.joined(separator: "، ")
    }
}

/// One app in the list: its tile, its name, what it is doing (or its state and version), and an update badge.
private struct AppListRow: View {
    private let app: ManagedApp
    @Environment(\.dynamicTypeSize) private var typeSize

    init(app: ManagedApp) {
        self.app = app
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if !typeSize.isAccessibilitySize {
                ManagedAppIcon(app: app, size: 44)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(app.displayName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let product = app.productName, product != app.displayName {
                        Text(verbatim: product)
                            .font(.footnote)
                            .foregroundStyle(Palette.inkMuted)
                            .lineLimit(1)
                    }
                }
                if app.isBusy {
                    HStack(spacing: 6) {
                        InlineSpinner()
                        Text(app.op?.text ?? "يشتغل…")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .transition(.opacity)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        RunStateLabel(app.state)
                        if let version = app.version {
                            Text(verbatim: Fmt.ltr(version))
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(Palette.inkMuted)
                                .lineLimit(1)
                        }
                    }
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if app.update {
                UpdateBadge()
            }
            FzyGlyph("Icon/Forward", size: 13, relativeTo: .footnote)
                .foregroundStyle(Palette.inkMuted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }
}
