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
                Text("التقرير يتجهّز تلقائياً كل جمعة الساعة 10 الصبح، ويطلع هنا.")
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
            // Standard row insets, so the header lines up with the sections under it.
            Section {
                header
                    .listRowBackground(Color.clear)
            }

            if let error = model.reportError {
                Section {
                    NoticeBanner(text: error.message, tone: .warning)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                }
            }

            if !report.lines.isEmpty {
                Section {
                    ForEach(report.lines.indexedTexts) { line in
                        // On screen exactly as the desktop wrote it; VoiceOver skips the emoji names.
                        Text(line.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 2)
                            .accessibilityLabel(Self.spoken(line.text))
                    }
                } header: {
                    Text("الملخص")
                        .foregroundStyle(Color.secondaryText)
                }
            }

            if let backups = report.backups {
                Section {
                    NightsRow(nights: backups.nights ?? 0)
                    ForEach(backups.missing.indexedTexts) { item in
                        Label {
                            Text("ما انتسخ: \(item.text)")
                        } icon: {
                            Image(systemName: "moon.zzz.fill")
                                .foregroundStyle(Color.statusAmber)
                        }
                    }
                    if let latestAt = backups.latestAt {
                        ValueRow(title: "آخر نسخة", value: Fmt.relative(latestAt))
                    }
                    if let errors = backups.errors, errors > 0 {
                        ValueRow(title: "ملفات ما انتسخت", value: String(errors))
                    }
                } header: {
                    Text("النسخ الاحتياطي")
                        .foregroundStyle(Color.secondaryText)
                }
            }

            Section {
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
                        Text("ما صار شي يقلق خلال الأسبوع")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.statusGreen)
                    }
                }
            } header: {
                Text("المشاكل والتنبيهات")
                    .foregroundStyle(Color.secondaryText)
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
                        if let size = report.backups?.latestSize, size > 0 {
                            ValueRow(title: "حجم آخر نسخة", value: Fmt.bytes(size))
                        }
                        if let photos = report.photos {
                            ValueRow(title: "كل الصور", value: Fmt.count(photos.total))
                            if let videos = photos.videos {
                                ValueRow(title: "الفيديو", value: Fmt.count(videos))
                            }
                            if let added = photos.added {
                                ValueRow(title: "انضاف خلال الأسبوع", value: addedText(photos: added, videos: photos.videosAdded))
                            }
                        }
                        if let updates = report.updates, updates > 0 {
                            ValueRow(title: "تحديثات للتطبيقات", value: String(updates))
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
                Text(kicker)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.secondaryText)
                Text(range)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(kicker)
                    .font(.title2.weight(.bold))
            }
            if let made = madeText {
                Text(made)
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The title without the dates: the desktop writes them into the title too ("تقرير الأسبوع " + range), and they are
    /// already the big line under it. The range itself stays exactly as the desktop sent it.
    private var kicker: String {
        var text = report.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let range = report.range, !range.isEmpty {
            text = text.replacingOccurrences(of: range, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.isEmpty ? "تقرير الأسبوع" : text
    }

    private var hasDetails: Bool {
        let latestSize: Double = report.backups?.latestSize ?? 0
        let updates: Int = report.updates ?? 0
        return report.f != nil || report.e != nil || report.photos != nil || latestSize > 0 || updates > 0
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

    /// Only what was really added, "412 صورة و38 فيديو"; "ما فيه" when nothing was (never "-3 صورة").
    private func addedText(photos: Int, videos: Int?) -> String {
        var parts: [String] = []
        if photos > 0 {
            parts.append(Fmt.counted(photos, one: "صورة وحدة", two: "صورتين", few: "صور", many: "صورة"))
        }
        if let videos, videos > 0 {
            parts.append(Fmt.counted(videos, one: "فيديو واحد", two: "فيديوين", few: "فيديوهات", many: "فيديو"))
        }
        return parts.isEmpty ? "ما فيه" : parts.joined(separator: " و")
    }

    /// A summary line as VoiceOver should say it: without the desktop's leading emoji (VoiceOver would read its name,
    /// like "floppy disk"), with "تنبيه:" for the warning sign, and without a closing ✅.
    private static func spoken(_ line: String) -> String {
        let icons: Set<UInt32> = [0x2705, 0x26A0, 0x2139, 0x1F4F8, 0x1F4BE, 0x1F5C4, 0x2601, 0x2B06]
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        var prefix = ""
        if let first = text.first, let scalar = first.unicodeScalars.first, icons.contains(scalar.value) {
            if scalar.value == 0x26A0 { prefix = "تنبيه: " }
            text = String(text.dropFirst().drop(while: { $0.isWhitespace }))
        }
        if let last = text.last, let scalar = last.unicodeScalars.first, scalar.value == 0x2705 {
            text = String(text.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return prefix + text
    }
}

/// Seven dots, one per night of the week: filled green = backed up, an empty ring = missed.
private struct NightsRow: View {
    let nights: Int
    /// The dots grow with Dynamic Type. Left internal, so `NightsRow(nights:)` stays usable whatever the compiler
    /// does with private wrapped properties.
    @ScaledMetric(relativeTo: .body) var dot: CGFloat = 11
    @Environment(\.dynamicTypeSize) private var typeSize

    private var done: Int { min(max(nights, 0), 7) }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ليالي النسخ")
                    dots
                    countText
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 8) {
                    Text("ليالي النسخ")
                    Spacer(minLength: 8)
                    dots
                    countText
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("ليالي النسخ")
        .accessibilityValue("\(done) من 7")
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { index in
                Group {
                    if index < done {
                        Circle().fill(Color.statusGreen)
                    } else {
                        Circle().strokeBorder(Color.secondary, lineWidth: 1.5)
                    }
                }
                .frame(width: dot, height: dot)
            }
        }
    }

    private var countText: some View {
        Text(verbatim: "\(done) من 7")
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Color.secondaryText)
    }
}

private struct ReportDriveRow: View {
    let name: String
    let drive: DriveInfo
    @Environment(\.dynamicTypeSize) private var typeSize

    /// In the desktop's words: the growth over the report's week, and how long the free space lasts in months.
    private var detail: String? {
        var parts: [String] = []
        if let growth = drive.growth, growth > 0 {
            parts.append("زاد \(Fmt.bytes(growth)) خلال الأسبوع")
        }
        if let weeks = drive.weeksLeft, weeks.isFinite, weeks >= 0 {
            if weeks < 8 {
                let count = Int(weeks.rounded())
                if count < 1 {
                    // Never "0 أسبوع".
                    parts.append("يكفي أقل من أسبوع")
                } else {
                    parts.append("يكفي تقريباً " + Fmt.counted(count, one: "أسبوع واحد", two: "أسبوعين", few: "أسابيع", many: "أسبوع"))
                }
            } else if weeks < 104 {
                let months = Int((weeks / 4.3).rounded())
                parts.append("يكفي تقريباً " + Fmt.counted(months, one: "شهر واحد", two: "شهرين", few: "أشهر", many: "شهر"))
            } else {
                parts.append("يكفي أكثر من سنتين")
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // The amount moves under the name at accessibility text sizes instead of squeezing it.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                    amountText
                }
            } else {
                HStack {
                    Text(name)
                    Spacer(minLength: 8)
                    amountText
                }
            }
            if let fraction = drive.fraction {
                CapacityBar(fraction: fraction, tint: drive.tint)
            }
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var amountText: some View {
        Text(Fmt.ltr("\(Fmt.bytes(drive.usedBytes)) / \(Fmt.bytes(drive.total))"))
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Color.secondaryText)
    }
}

#Preview("التقرير") {
    ReportView()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
