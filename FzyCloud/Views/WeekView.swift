import SwiftUI
import UIKit

/// The Report room: the weekly report as a short letter. The week's dates on top, the seven nights of backups under
/// the moon, the desktop's summary, the problems, and the numbers one tap away. Older weeks from a menu.
struct WeekView: View {
    @Environment(AppModel.self) private var model

    init() {}

    var body: some View {
        content
            .background(Theme.page)
            // Picking another week cancels the load still running for the previous pick.
            .task(id: model.selectedReportID) {
                await model.loadReportIfNeeded()
            }
    }

    @ViewBuilder
    private var content: some View {
        if let report = model.report {
            WeekContent(report: report)
                .id(report.id)
                .overlay {
                    if model.reportSwitching {
                        ProgressView()
                            .controlSize(.large)
                            .padding(24)
                            .background(Theme.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                    .strokeBorder(Theme.hairline, lineWidth: 1)
                            }
                            .accessibilityLabel("يجيب التقرير")
                    }
                }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        RoomTitle("التقرير")
                        if model.reportHistory.count > 1 {
                            WeekHistoryMenu()
                        }
                    }
                    .padding(.top, 16)

                    if let error = model.reportError {
                        LoadFailureView(error: error, what: "التقرير") {
                            await model.loadReport(id: model.selectedReportID)
                        }
                    } else if model.reportLoaded {
                        EmptyStateView(
                            symbol: "doc.text",
                            title: "ما فيه تقرير للحين",
                            message: "التقرير يتجهّز تلقائياً كل جمعة الساعة 10 الصبح، ويطلع هنا."
                        ) {
                            AsyncActionButton("تحديث") {
                                await model.loadReport(id: model.selectedReportID)
                            }
                        }
                    } else {
                        ProgressView()
                            .controlSize(.large)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .statusBarScrim()
        }
    }
}

/// "أسابيع سابقة": the report history as a menu.
private struct WeekHistoryMenu: View {
    @Environment(AppModel.self) private var model

    init() {}

    var body: some View {
        @Bindable var model = model

        Menu {
            Picker("التقارير السابقة", selection: $model.reportSelection) {
                ForEach(model.reportHistory) { ref in
                    Text(ref.label).tag(ref.id)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .accessibilityHidden(true)
                Text("أسابيع سابقة")
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Theme.surface, in: .capsule)
            .overlay {
                Capsule().strokeBorder(Theme.hairline, lineWidth: 1)
            }
            .contentShape(.capsule)
        }
        .disabled(model.reportLoading)
        .accessibilityLabel("التقارير السابقة")
    }
}

private struct WeekContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let report: WeeklyReport
    @State private var showsDetails = false

    init(report: WeeklyReport) {
        self.report = report
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.top, 16)

                if model.reportHistory.count > 1 {
                    WeekHistoryMenu()
                        .padding(.top, 16)
                }

                if let error = model.reportError {
                    NoticeView(text: error.message, tone: .warning)
                        .padding(.top, 20)
                }

                if let backups = report.backups {
                    NightsPanel(backups: backups)
                        .padding(.top, 24)
                }

                if !report.lines.isEmpty {
                    SectionLabel("الملخص")
                        .padding(.top, 32)
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(report.lines.indexedTexts) { line in
                            SummaryLine(text: line.text)
                            if line.id < report.lines.count - 1 {
                                Hairline()
                            }
                        }
                    }
                    .surface()
                    .padding(.top, 12)
                }

                SectionLabel("المشاكل والتنبيهات", detail: problemCount > 0 ? problemSummary : nil)
                    .padding(.top, 32)
                problems
                    .padding(.top, 12)

                // The summary already says most of this: the numbers stay one tap away.
                if hasDetails {
                    detailsToggle
                        .padding(.top, 24)
                    if showsDetails {
                        details
                            .padding(.top, 12)
                            .transition(.opacity)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .refreshable {
            await model.loadReport(id: model.selectedReportID)
        }
        .statusBarScrim()
    }

    // MARK: Header

    /// The week's dates are the big line; the title and when it was made sit quietly around them.
    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let range = report.range, !range.isEmpty {
                Text(kicker)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.inkSecondary)
                Text(range)
                    .font(.largeTitle.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(kicker)
                    .font(.largeTitle.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let made = madeText {
                Text(made)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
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

    private var madeText: String? {
        guard let made = report.made, let date = APIDate.parse(made) else { return nil }
        let when = "تجهّز \(Fmt.relative(date))"
        return report.auto == true ? "\(when) تلقائياً" : when
    }

    // MARK: Problems

    private var problemCount: Int {
        (report.problems?.bad ?? 0) + (report.problems?.warn ?? 0)
    }

    private var problemSummary: String {
        "مشاكل: \(report.problems?.bad ?? 0) · تنبيهات: \(report.problems?.warn ?? 0)"
    }

    @ViewBuilder
    private var problems: some View {
        if let problems = report.problems, !problems.items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(problems.items.enumerated()), id: \.element.id) { index, event in
                    LogRow(event: event, showsDay: true, isLast: index == problems.items.count - 1)
                }
            }
            .padding(.bottom, -20)
            .surface()
        } else if problemCount > 0 {
            NoticeView(text: problemSummary, tone: .warning)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.good)
                    .accessibilityHidden(true)
                Text("ما صار شي يقلق خلال الأسبوع")
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .surface()
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Details

    private var hasDetails: Bool {
        let latestSize: Double = report.backups?.latestSize ?? 0
        let updates: Int = report.updates ?? 0
        return report.f != nil || report.e != nil || report.photos != nil || latestSize > 0 || updates > 0
    }

    private var detailsToggle: some View {
        Button {
            withAnimation(Motion.adaptive(reduceMotion)) {
                showsDetails.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                Text("أرقام الأسبوع")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Text(showsDetails ? "أخفِ" : "اعرض")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.accentText)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accentText)
                    .rotationEffect(.degrees(showsDetails ? 180 : 0))
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("أرقام الأسبوع")
        .accessibilityValue(showsDetails ? "ظاهرة" : "مخفية")
        .accessibilityHint(showsDetails ? "يخفي الأرقام" : "يعرض الأرقام")
        .accessibilityAddTraits(.isButton)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 16) {
            if report.f != nil || report.e != nil {
                VStack(alignment: .leading, spacing: 16) {
                    if let f = report.f {
                        WeekDriveRow(name: "قرص السحابة (F)", drive: f)
                    }
                    if report.f != nil && report.e != nil {
                        Hairline()
                    }
                    if let e = report.e {
                        WeekDriveRow(name: "قرص النسخ (E)", drive: e)
                    }
                }
                .surface()
            }

            VStack(alignment: .leading, spacing: 14) {
                if let size = report.backups?.latestSize, size > 0 {
                    PlainRow(title: "حجم آخر نسخة", value: Fmt.bytes(size))
                }
                if let photos = report.photos {
                    PlainRow(title: "كل الصور", value: Fmt.count(photos.total))
                    if let videos = photos.videos {
                        PlainRow(title: "الفيديو", value: Fmt.count(videos))
                    }
                    if let added = photos.added {
                        PlainRow(title: "انضاف خلال الأسبوع", value: addedText(photos: added, videos: photos.videosAdded))
                    }
                }
                if let updates = report.updates, updates > 0 {
                    PlainRow(title: "تحديثات للتطبيقات", value: String(updates))
                }
            }
            .surface()
        }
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
}

/// The report's bright element: seven moons, one per night, lit for each night that was backed up.
private struct NightsPanel: View {
    let backups: ReportBackups
    @ScaledMetric(relativeTo: .title3) private var moonSize: CGFloat = 22

    init(backups: ReportBackups) {
        self.backups = backups
    }

    private var done: Int { min(max(backups.nights ?? 0, 0), 7) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("ليالي النسخ")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                Text(verbatim: "\(done) من 7")
                    .font(.system(.largeTitle, design: .rounded, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.ink)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("ليالي النسخ")
            .accessibilityValue("\(done) من 7")

            // The first nights lit from the reading side.
            HStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { index in
                    Image(systemName: index < done ? "moon.fill" : "moon")
                        .font(.system(size: min(moonSize, 30)))
                        .foregroundStyle(index < done ? Night.moon : Theme.inkSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)

            if !backups.missing.isEmpty || backups.latestAt != nil || (backups.errors ?? 0) > 0 {
                VStack(alignment: .leading, spacing: 12) {
                    Hairline()
                    ForEach(backups.missing.indexedTexts) { item in
                        Label {
                            Text("ما انتسخ: \(item.text)")
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink)
                        } icon: {
                            Image(systemName: "moon.zzz")
                                .font(.subheadline)
                                .foregroundStyle(Night.warn)
                        }
                    }
                    if let latestAt = backups.latestAt {
                        PlainRow(title: "آخر نسخة", value: Fmt.relative(latestAt))
                    }
                    if let errors = backups.errors, errors > 0 {
                        PlainRow(title: "ملفات ما انتسخت", value: String(errors), valueColor: Theme.warnText)
                    }
                }
            }
        }
        .nightSurface(padding: 24)
    }
}

/// A line of the desktop's summary, with its leading emoji turned into a line icon. VoiceOver hears it without the
/// emoji names, with "تنبيه:" for the warning sign.
private struct SummaryLine: View {
    let symbol: String?
    let isWarning: Bool
    let shown: String
    let spoken: String
    @ScaledMetric(relativeTo: .body) private var markWidth: CGFloat = 24

    init(text: String) {
        let parsed = SummaryLine.parse(text)
        self.symbol = parsed.symbol
        self.isWarning = parsed.warning
        self.shown = parsed.text
        self.spoken = parsed.warning ? "تنبيه: " + parsed.text : parsed.text
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol ?? "circle.fill")
                .font(symbol == nil ? Font.system(size: 6) : Font.body)
                .foregroundStyle(isWarning ? Theme.warn : Theme.inkMuted)
                .frame(width: markWidth)
                .accessibilityHidden(true)
            Text(shown)
                .font(.body)
                .foregroundStyle(Theme.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// The desktop starts each line with an emoji (📸 💾 🗄️ ☁️ ⚠️ ℹ️ ⬆️ ✅) and may end one with ✅.
    private static func parse(_ line: String) -> (symbol: String?, warning: Bool, text: String) {
        let icons: [UInt32: String] = [
            0x1F4F8: "photo.on.rectangle",
            0x1F4BE: "externaldrive",
            0x1F5C4: "archivebox",
            0x2601: "cloud",
            0x26A0: "exclamationmark.triangle.fill",
            0x2139: "info.circle",
            0x2B06: "arrow.up.circle",
            0x2705: "checkmark.circle"
        ]
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        var symbol: String?
        var warning = false
        if let first = text.first, let scalar = first.unicodeScalars.first, let name = icons[scalar.value] {
            symbol = name
            warning = scalar.value == 0x26A0
            text = String(text.dropFirst().drop(while: { $0.isWhitespace }))
        }
        if let last = text.last, let scalar = last.unicodeScalars.first, scalar.value == 0x2705 {
            text = String(text.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (symbol, warning, text)
    }
}

/// A drive in the report: used of total, a meter, the week's growth and how long the free space lasts.
private struct WeekDriveRow: View {
    let name: String
    let drive: DriveInfo
    @Environment(\.dynamicTypeSize) private var typeSize

    init(name: String, drive: DriveInfo) {
        self.name = name
        self.drive = drive
    }

    /// In the desktop's words: the growth over the report's week, and how long the free space lasts.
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
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        VStack(alignment: .leading, spacing: 10) {
            layout {
                Text(name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                if !typeSize.isAccessibilitySize {
                    Spacer(minLength: 8)
                }
                Text(Fmt.ltr("\(Fmt.bytes(drive.usedBytes)) / \(Fmt.bytes(drive.total))"))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let fraction = drive.fraction {
                CapacityMeter(fraction: fraction, tint: drive.tint)
            }
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("التقرير") {
    WeekView()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
