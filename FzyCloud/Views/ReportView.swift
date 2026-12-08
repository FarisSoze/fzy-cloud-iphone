import SwiftUI
import UIKit

/// التقرير: the weekly report, with older reports in a picker.
struct ReportView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("التقرير")
                .toolbarTitleDisplayMode(.inline)
                .background(Color.groupedBackground)
                .toolbar {
                    if model.reportHistory.count > 1 {
                        ToolbarItem(placement: .topBarTrailing) {
                            ReportHistoryMenu()
                        }
                    }
                }
        }
        // Picking another week cancels the load still running for the previous pick.
        .task(id: model.selectedReportID) {
            await model.loadReportIfNeeded()
        }
    }

    @ViewBuilder
    private var content: some View {
        if let report = model.report {
            ReportContent(report: report)
                .id(report.id)
                .overlay {
                    if model.reportSwitching {
                        ProgressView()
                            .controlSize(.large)
                            .padding(24)
                            .background(.regularMaterial, in: .rect(cornerRadius: 18, style: .continuous))
                            .accessibilityLabel("يجيب التقرير")
                    }
                }
        } else if let error = model.reportError {
            LoadFailureView(error: error, what: "التقرير") {
                await model.loadReport(id: model.selectedReportID)
            }
        } else if model.reportLoaded {
            ContentUnavailableView {
                Label("ما فيه تقرير للحين", systemImage: "doc.text")
            } description: {
                Text("التقرير الأسبوعي يتجهّز تلقائياً على الكمبيوتر كل أسبوع.")
            } actions: {
                Button {
                    Task { await model.loadReport(id: model.selectedReportID) }
                } label: {
                    if model.reportLoading {
                        ProgressView()
                    } else {
                        Text("تحديث")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(model.reportLoading)
            }
        } else {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct ReportHistoryMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Menu {
            Picker("التقارير السابقة", selection: $model.reportSelection) {
                ForEach(model.reportHistory) { ref in
                    Text(ref.label).tag(ref.id)
                }
            }
        } label: {
            Label("التقارير السابقة", systemImage: "calendar")
        }
        .disabled(model.reportLoading)
    }
}

private struct ReportContent: View {
    @Environment(AppModel.self) private var model
    let report: WeeklyReport

    var body: some View {
        List {
            Section {
                header
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
            }

            if let error = model.reportError {
                Section {
                    NoticeBanner(text: error.message, tone: .warning)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                }
            }

            if !report.lines.isEmpty {
                Section("الملخص") {
                    ForEach(report.lines.indexedTexts) { line in
                        Text(line.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 2)
                    }
                }
            }

            if let backups = report.backups {
                Section("النسخ الاحتياطي") {
                    NightsRow(nights: backups.nights ?? 0)
                    ForEach(backups.missing.indexedTexts) { item in
                        Label {
                            Text("ما انتسخ: \(item.text)")
                        } icon: {
                            Image(systemName: "moon.zzz")
                                .foregroundStyle(Color.statusAmber)
                        }
                    }
                    if let latestAt = backups.latestAt {
                        LabeledContent("آخر نسخة", value: Fmt.relative(latestAt))
                    }
                    if let errors = backups.errors, errors > 0 {
                        LabeledContent("أخطاء", value: String(errors))
                    }
                }
            }

            Section("المشاكل") {
                if let problems = report.problems, !problems.items.isEmpty {
                    ForEach(problems.items) { event in
                        EventRow(event: event, showsDay: true)
                    }
                } else if problemCount > 0 {
                    Label {
                        Text(problemSummary)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.statusAmber)
                    }
                } else {
                    Label {
                        Text("ما صار شي يقلق هالأسبوع")
                    } icon: {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Color.statusGreen)
                    }
                }
            }

            // The summary lines already say most of this: the numbers stay one tap away.
            if hasDetails {
                Section {
                    DisclosureGroup("تفاصيل أكثر") {
                        if let f = report.f {
                            ReportDriveRow(name: "قرص السحابة (F)", drive: f)
                        }
                        if let e = report.e {
                            ReportDriveRow(name: "قرص النسخ (E)", drive: e)
                        }
                        if let size = report.backups?.latestSize {
                            LabeledContent("حجم آخر نسخة", value: Fmt.bytes(size))
                        }
                        if let photos = report.photos {
                            LabeledContent("كل الصور", value: Fmt.count(photos.total))
                            if let videos = photos.videos {
                                LabeledContent("الفيديو", value: Fmt.count(videos))
                            }
                            if let added = photos.added {
                                LabeledContent("انضاف هالأسبوع", value: addedText(photos: added, videos: photos.videosAdded))
                            }
                        }
                        if let updates = report.updates, updates > 0 {
                            LabeledContent("تحديثات جاهزة", value: String(updates))
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await model.loadReport(id: model.selectedReportID)
        }
    }

    /// The week's dates are the big line; the title and when it was made sit quietly around them.
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let range = report.range, !range.isEmpty {
                Text(report.title ?? "تقرير الأسبوع")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(range)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(report.title ?? "تقرير الأسبوع")
                    .font(.title2.weight(.bold))
            }
            if let made = madeText {
                Text(made)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var hasDetails: Bool {
        report.f != nil || report.e != nil || report.photos != nil || report.backups?.latestSize != nil
            || (report.updates ?? 0) > 0
    }

    private var madeText: String? {
        guard let made = report.made, let date = APIDate.parse(made) else { return nil }
        let when = "تجهّز \(Fmt.relative(date))"
        return report.auto == true ? "\(when) تلقائياً" : when
    }

    private var problemCount: Int {
        (report.problems?.bad ?? 0) + (report.problems?.warn ?? 0)
    }

    private var problemSummary: String {
        "مشاكل: \(report.problems?.bad ?? 0) · تنبيهات: \(report.problems?.warn ?? 0)"
    }

    private func addedText(photos: Int, videos: Int?) -> String {
        let photoText = Fmt.counted(photos, one: "صورة وحدة", two: "صورتين", few: "صور", many: "صورة")
        guard let videos, videos > 0 else { return photoText }
        let videoText = Fmt.counted(videos, one: "فيديو واحد", two: "فيديوين", few: "فيديوهات", many: "فيديو")
        return "\(photoText) و\(videoText)"
    }
}

/// Seven dots, one per night of the week: filled green = backed up, an empty ring = missed.
private struct NightsRow: View {
    let nights: Int

    var body: some View {
        let done = min(max(nights, 0), 7)
        HStack(spacing: 8) {
            Text("ليالي النسخ")
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { index in
                    Group {
                        if index < done {
                            Circle().fill(Color.statusGreen)
                        } else {
                            Circle().strokeBorder(Color.secondary, lineWidth: 1.5)
                        }
                    }
                    .frame(width: 11, height: 11)
                }
            }
            Text(verbatim: "\(done) من 7")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("ليالي النسخ")
        .accessibilityValue("\(done) من 7")
    }
}

private struct ReportDriveRow: View {
    let name: String
    let drive: DriveInfo

    private var detail: String? {
        var parts: [String] = []
        if let growth = drive.growth, growth > 0 {
            parts.append("يزيد تقريباً \(Fmt.bytes(growth)) بالأسبوع")
        }
        if let weeks = drive.weeksLeft, weeks.isFinite, weeks >= 0 {
            if weeks > 520 {
                parts.append("يكفي سنين")
            } else {
                let count = Int(weeks.rounded())
                parts.append("يكفي تقريباً " + Fmt.counted(count, one: "أسبوع واحد", two: "أسبوعين", few: "أسابيع", many: "أسبوع"))
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(name)
                Spacer(minLength: 8)
                Text(Fmt.ltr("\(Fmt.bytes(drive.usedBytes)) / \(Fmt.bytes(drive.total))"))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if let fraction = drive.fraction {
                CapacityBar(fraction: fraction, tint: drive.tint)
            }
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

#Preview("التقرير") {
    ReportView()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
