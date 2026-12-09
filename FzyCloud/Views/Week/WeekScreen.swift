import SwiftUI
import UIKit

/// التقرير: the week as a cover, the seven nights of backups, what went wrong, the PC's own summary, and the numbers
/// behind one tap. Older weeks are capsules under the title.
struct WeekScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ScreenTitle("التقرير", subtitle: "يتجهّز تلقائياً كل جمعة.")
                    .padding(.horizontal, 20)

                if model.reportHistory.count > 1 {
                    WeekPicker()
                }

                content
                    .padding(.horizontal, 20)
            }
            .padding(.bottom, 28)
        }
        .refreshable {
            await model.loadReport(id: model.selectedReportID)
        }
        .background {
            GlowBackdrop(tint: Color(uiColor: .systemIndigo))
        }
        // Picking another week cancels the load still running for the previous pick.
        .task(id: model.selectedReportID) {
            await model.loadReportIfNeeded()
        }
    }

    @ViewBuilder
    private var content: some View {
        if let report = model.report {
            // One week replaces the other in place (a crossfade), never stacked under it.
            ZStack(alignment: .top) {
                WeekBody(report: report)
                    .id(report.id)
                    .transition(.opacity)
            }
            .animation(Motion.choose(Motion.out(0.3), reduceMotion: reduceMotion), value: report.id)
            .opacity(model.reportSwitching ? 0.4 : 1)
            .animation(Motion.out(0.2), value: model.reportSwitching)
            .overlay(alignment: .top) {
                if model.reportSwitching {
                    LoadingCapsule("يجيب التقرير…")
                        .padding(.top, 60)
                        .transition(.opacity)
                }
            }
        } else if let error = model.reportError {
            LoadFailure(error: error, what: "التقرير") {
                await model.loadReport(id: model.selectedReportID)
            }
        } else if model.reportLoaded {
            EmptyState(
                symbol: "Icon/ReportDocument",
                title: "ما فيه تقرير للحين",
                message: "التقرير يتجهّز تلقائياً كل جمعة الساعة 10 الصبح، ويطلع هنا.",
                actionTitle: "تحديث",
                action: { await model.loadReport(id: model.selectedReportID) }
            )
            .disabled(model.reportLoading)
        } else {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, minHeight: 240)
        }
    }
}

// MARK: - Week picker

/// The weeks as capsules, newest first; the one on screen is filled.
private struct WeekPicker: View {
    @Environment(AppModel.self) private var model

    init() {}

    var body: some View {
        let picked = model.reportSelection

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.reportHistory) { ref in
                    let selected = picked == ref.id
                    Button {
                        model.reportSelection = ref.id
                    } label: {
                        Text(ref.label)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? Palette.ctaInk : Color.primary)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(selected ? Palette.cta : Palette.surface, in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(selected ? Color.clear : Palette.hairline, lineWidth: 0.5)
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressScale())
                    .disabled(model.reportLoading)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("التقارير السابقة")
        .animation(Motion.out(0.2), value: picked)
    }
}

// MARK: - One week

private struct WeekBody: View {
    @Environment(AppModel.self) private var model
    private let report: WeeklyReport

    init(report: WeeklyReport) {
        self.report = report
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            cover

            if let error = model.reportError {
                Notice(error.message, tone: .warning)
            }

            if let backups = report.backups {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeading("ليالي النسخ")
                    Panel {
                        VStack(alignment: .leading, spacing: 18) {
                            NightsStrip(nights: backups.nights ?? 0)
                            if !backups.missing.isEmpty || backups.latestAt != nil || (backups.errors ?? 0) > 0 {
                                Hairline()
                            }
                            ForEach(backups.missing.indexedTexts) { item in
                                Label {
                                    Text("لم يُنسخ: \(item.text)")
                                        .fixedSize(horizontal: false, vertical: true)
                                } icon: {
                                    FzyGlyph("Icon/NightMissed", size: 15, relativeTo: .subheadline)
                                        .foregroundStyle(Palette.inkWarn)
                                }
                                .font(.subheadline)
                            }
                            if let latestAt = backups.latestAt {
                                PlainValueRow(title: "آخر نسخة", value: Fmt.relative(latestAt))
                            }
                            if let errors = backups.errors, errors > 0 {
                                PlainValueRow(title: "ملفات لم تُنسخ", value: String(errors))
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                SectionHeading("المشاكل والتنبيهات")
                Panel(padding: 0) {
                    problems
                }
            }

            if !report.lines.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeading("بكلام الكمبيوتر")
                    Panel(padding: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(report.lines.indexedTexts) { line in
                                if line.id > 0 {
                                    Hairline().padding(.leading, 18)
                                }
                                // On screen exactly as the desktop wrote it; VoiceOver skips the emoji names.
                                Text(line.text)
                                    .font(.body)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 14)
                                    .accessibilityLabel(Self.spoken(line.text))
                            }
                        }
                    }
                }
            }

            // The lines above already say most of this: the numbers stay one tap away.
            if hasDetails {
                Expandable(title: "تفاصيل أكثر") {
                    details
                }
            }
        }
    }

    // MARK: Cover

    /// The week's dates are the big line; the title and when it was made sit quietly around them.
    private var cover: some View {
        VStack(alignment: .leading, spacing: 6) {
            FzyGlyph("Icon/DateRange", size: 20, relativeTo: .title3)
                .foregroundStyle(Color.accentColor)
                .padding(.bottom, 6)
                .accessibilityHidden(true)
            if let range = report.range, !range.isEmpty {
                Text(kicker)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.inkMuted)
                Text(range)
                    .font(.title.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(kicker)
                    .font(.title.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let made = madeText {
                Text(made)
                    .font(.footnote)
                    .foregroundStyle(Palette.inkMuted)
                    .padding(.top, 2)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                PanelBackground()
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.10), Color(uiColor: .systemIndigo).opacity(0.04)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        }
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

    @ViewBuilder
    private var problems: some View {
        if let items = report.problems?.items, !items.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, event in
                    TimelineRow(event: event, showsDay: true, isFirst: index == 0, isLast: index == items.count - 1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        } else if problemCount > 0 {
            ProblemsLine(
                symbol: "Icon/StatusWarning",
                ink: Palette.inkWarn,
                text: "مشاكل: \(report.problems?.bad ?? 0) · تنبيهات: \(report.problems?.warn ?? 0)"
            )
        } else {
            ProblemsLine(symbol: "Icon/StatusGood", ink: Palette.inkGood, text: "ما صار شي يقلق خلال الأسبوع")
        }
    }

    private var problemCount: Int {
        (report.problems?.bad ?? 0) + (report.problems?.warn ?? 0)
    }

    // MARK: Details

    private var hasDetails: Bool {
        let latestSize: Double = report.backups?.latestSize ?? 0
        let updates: Int = report.updates ?? 0
        return report.f != nil || report.e != nil || report.photos != nil || latestSize > 0 || updates > 0
    }

    @ViewBuilder
    private var details: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let f = report.f {
                WeekDriveRow(name: "قرص السحابة (F)", drive: f)
            }
            if let e = report.e {
                WeekDriveRow(name: "قرص النسخ (E)", drive: e)
            }
            if let size = report.backups?.latestSize, size > 0 {
                PlainValueRow(title: "حجم آخر نسخة", value: Fmt.bytes(size))
            }
            if let photos = report.photos {
                PlainValueRow(title: "كل الصور", value: Fmt.count(photos.total))
                if let videos = photos.videos {
                    PlainValueRow(title: "الفيديو", value: Fmt.count(videos))
                }
                if let added = photos.added {
                    PlainValueRow(title: "أُضيف هالأسبوع", value: addedText(photos: added, videos: photos.videosAdded))
                }
            }
            if let updates = report.updates, updates > 0 {
                PlainValueRow(title: "تحديثات للتطبيقات", value: String(updates))
            }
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

// MARK: - Parts

/// Seven upright bars, one per night: filled green = backed up, an empty well = missed. The bars lead (on the right),
/// the count sits large after them (on the left).
private struct NightsStrip: View {
    private let nights: Int
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = 34
    @Environment(\.dynamicTypeSize) private var typeSize

    init(nights: Int) {
        self.nights = nights
    }

    private var done: Int { min(max(nights, 0), 7) }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 18))

        layout {
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(index < done ? Palette.good : Palette.well)
                        .overlay {
                            if index >= done {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(Palette.hairline, lineWidth: 1)
                            }
                        }
                        .frame(maxWidth: 22)
                        .frame(height: min(barHeight, 56))
                }
            }
            // Night one first in reading order (right to left), like the week itself.
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                Text(Fmt.ltr("\(done) / 7"))
                    .font(.largeTitle.weight(.bold).monospacedDigit())
                Text(done == 7 ? "كل الليالي نُسخت" : "ليالي نُسخت")
                    .font(.footnote)
                    .foregroundStyle(Palette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("ليالي النسخ")
        .accessibilityValue("\(done) من 7")
    }
}

/// A single line with a symbol, for the problems panel when there is no list.
private struct ProblemsLine: View {
    private let symbol: String
    private let ink: Color
    private let text: String

    init(symbol: String, ink: Color, text: String) {
        self.symbol = symbol
        self.ink = ink
        self.text = text
    }

    var body: some View {
        Label {
            Text(text)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            FzyGlyph(symbol)
                .foregroundStyle(ink)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A name and its value on the far side (under it at accessibility text sizes). One VoiceOver stop.
struct PlainValueRow: View {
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
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                    Spacer(minLength: 8)
                    Text(value)
                        .foregroundStyle(Palette.inkMuted)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// A drive in the details: used / total, a meter, and how the week changed it.
private struct WeekDriveRow: View {
    private let name: String
    private let drive: DriveInfo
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
        VStack(alignment: .leading, spacing: 8) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                    amountText
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    amountText
                }
            }
            if let fraction = drive.fraction {
                MeterBar(fraction: fraction, tint: drive.tint)
            }
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var amountText: some View {
        Text(Fmt.ltr("\(Fmt.bytes(drive.usedBytes)) / \(Fmt.bytes(drive.total))"))
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Palette.inkMuted)
    }
}

/// A panel that opens downwards on the drawer curve; its content fades in with it (one motion, not two).
private struct Expandable<Content: View>: View {
    private let title: String
    private let content: Content
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.choose(Motion.drawer(0.42), reduceMotion: reduceMotion)) {
                    expanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Color.primary)
                    Spacer(minLength: 8)
                    FzyGlyph("Icon/Expand", size: 15, relativeTo: .subheadline)
                        .foregroundStyle(Palette.inkMuted)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(20)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScale(scale: 0.99))
            .accessibilityValue(expanded ? "مفتوحة" : "مسكّرة")
            .accessibilityHint(expanded ? "يسكّر التفاصيل" : "يفتح التفاصيل")

            if expanded {
                VStack(alignment: .leading, spacing: 0) {
                    Hairline()
                    content
                        .padding(20)
                }
                .transition(
                    reduceMotion
                        ? AnyTransition.opacity
                        : AnyTransition.opacity.combined(with: .offset(y: -8))
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Clip the content while it opens, but not the panel's shadow.
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .background {
            PanelBackground()
        }
    }
}
