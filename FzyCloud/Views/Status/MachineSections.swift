import SwiftUI
import UIKit

extension DriveInfo {
    /// Fill for a drive, the same on Home and in the report: amber from 80 % full, red from 90 %.
    var tint: Color {
        let fraction = self.fraction ?? 0
        if fraction >= 0.9 { return Palette.bad }
        if fraction >= 0.8 { return Palette.warn }
        return Color.accentColor
    }
}

// MARK: - Space

/// The two drives as rings, side by side (stacked at accessibility text sizes).
struct CapacitySection: View {
    private let f: DriveInfo?
    private let e: DriveInfo?
    /// False while the PC is not answering: the numbers are the last ones it sent.
    private let isLive: Bool
    /// When those numbers arrived.
    private let updated: Date?
    /// Drive E as the backup panel sees it (`backup.attached`).
    private let attached: Bool?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(f: DriveInfo?, e: DriveInfo?, isLive: Bool, updated: Date?, attached: Bool?) {
        self.f = f
        self.e = e
        self.isLive = isLive
        self.updated = updated
        self.attached = attached
    }

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))

        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(
                "المساحة",
                note: isLive ? nil : "هذي آخر أرقام وصلت من الكمبيوتر، \(Fmt.relative(updated))"
            )
            Panel(padding: 18) {
                layout {
                    DriveRing(name: "قرص السحابة", letter: "F", info: f, isLive: isLive, attached: nil, stacked: stacked)
                    if !stacked {
                        Rectangle()
                            .fill(Palette.hairline)
                            .frame(width: 0.5)
                            .frame(maxHeight: .infinity)
                            .accessibilityHidden(true)
                    }
                    DriveRing(name: "قرص النسخ", letter: "E", info: e, isLive: isLive, attached: attached, stacked: stacked)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A drive as a ring of how full it is, its name, and used / total and free space under it.
private struct DriveRing: View {
    private let name: String
    private let letter: String
    private let info: DriveInfo?
    private let isLive: Bool
    private let attached: Bool?
    private let stacked: Bool
    @ScaledMetric(relativeTo: .title3) private var ringSize: CGFloat = 92

    init(name: String, letter: String, info: DriveInfo?, isLive: Bool, attached: Bool?, stacked: Bool) {
        self.name = name
        self.letter = letter
        self.info = info
        self.isLive = isLive
        self.attached = attached
        self.stacked = stacked
    }

    /// No numbers for the drive: "مو موصّل" only when the backup panel also says drive E is unplugged (the PC can send
    /// no numbers for a drive that is there), otherwise "مو متاح".
    private var missingText: String { letter == "E" && attached == false ? "مو موصّل" : "مو متاح" }

    private var hasNumbers: Bool { info?.total != nil }

    private var amountText: String {
        guard let info, hasNumbers else { return missingText }
        return Fmt.ltr("\(Fmt.bytes(info.usedBytes)) / \(Fmt.bytes(info.total))")
    }

    private var spoken: String {
        guard let info, hasNumbers else { return "\(name) \(letter)، \(missingText)" }
        let text = "\(name) \(letter)، مستخدم \(Fmt.bytes(info.usedBytes)) من \(Fmt.bytes(info.total))، فاضي \(Fmt.bytes(info.freeBytes))"
        return isLive ? text : text + "، آخر قيمة وصلت"
    }

    var body: some View {
        let size = min(ringSize, 150)
        let fraction = info?.fraction
        let tint = isLive ? (info?.tint ?? Color.accentColor) : Palette.idle

        VStack(alignment: stacked ? .leading : .center, spacing: 12) {
            ZStack {
                Circle()
                    .stroke(Palette.well, lineWidth: 9)
                if let fraction {
                    Circle()
                        .trim(from: 0, to: max(fraction, 0.015))
                        .stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        // Fills anticlockwise from the top: the way a right-to-left reader's eye travels.
                        .flipsForRightToLeftLayoutDirection(true)
                    Text(Fmt.ltr("\(Int((fraction * 100).rounded()))%"))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 14)
                        .contentTransition(.numericText())
                } else {
                    FzyGlyph("Icon/DriveMissing", size: 22, relativeTo: .title2)
                        .foregroundStyle(Palette.inkMuted)
                }
            }
            .frame(width: size, height: size)
            .animation(Motion.inOut(0.6), value: fraction)

            VStack(alignment: stacked ? .leading : .center, spacing: 3) {
                Text(verbatim: "\(name) (\(letter))")
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(stacked ? .leading : .center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(amountText)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Palette.inkMuted)
                    .multilineTextAlignment(stacked ? .leading : .center)
                    .fixedSize(horizontal: false, vertical: true)
                if let free = info?.freeBytes, hasNumbers {
                    Text("فاضي \(Fmt.bytes(free))")
                        .font(.footnote)
                        .foregroundStyle(Palette.inkMuted)
                        .multilineTextAlignment(stacked ? .leading : .center)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: stacked ? .leading : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// A slim horizontal meter (used in the weekly report's drive details).
struct MeterBar: View {
    private let fraction: Double
    private let tint: Color

    init(fraction: Double, tint: Color) {
        self.fraction = fraction
        self.tint = tint
    }

    var body: some View {
        let value = min(max(fraction, 0), 1)
        Capsule()
            .fill(Palette.well)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(tint)
                        .frame(width: value > 0 ? max(proxy.size.width * value, 8) : 0)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
    }
}

// MARK: - Photos

/// The photo library: one big number, then videos and the library's size.
struct LibrarySection: View {
    private let photos: PhotoStats
    /// False while the PC is not answering: VoiceOver says these are the last numbers that arrived.
    private let isLive: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(photos: PhotoStats, isLive: Bool) {
        self.photos = photos
        self.isLive = isLive
    }

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let stale = isLive ? "" : "آخر قيمة وصلت"

        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("الصور")
            Panel {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .center, spacing: 14) {
                        if !large {
                            TileIcon(name: "Tile/Photos", size: 48)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Fmt.count(photos.photos))
                                .font(.largeTitle.weight(.bold).monospacedDigit())
                                .lineLimit(large ? nil : 1)
                                .minimumScaleFactor(large ? 1 : 0.6)
                                .contentTransition(.numericText())
                            Text("صورة في المكتبة")
                                .font(.subheadline)
                                .foregroundStyle(Palette.inkMuted)
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(stale)

                    Hairline()

                    let layout = large
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
                    layout {
                        Fact(symbol: "Icon/Video", title: "فيديو", value: Fmt.count(photos.videos))
                            .accessibilityHint(stale)
                        Fact(symbol: "Icon/InternalDisk", title: "حجم المكتبة", value: Fmt.bytes(photos.bytes))
                            .accessibilityHint(stale)
                    }
                }
            }
        }
    }
}

// MARK: - The PC

/// The PC itself: memory, network and its mode, as rows with small coloured symbol squares.
struct ComputerSection: View {
    private let status: CloudStatus
    /// False while the PC is not answering: memory and network "now" are then unknown.
    private let isLive: Bool

    init(status: CloudStatus, isLive: Bool) {
        self.status = status
        self.isLive = isLive
    }

    private var ramText: String {
        guard isLive, let ram = status.ram, ram.used != nil || ram.total != nil else { return "—" }
        return Fmt.ltr("\(Fmt.bytes(ram.used)) / \(Fmt.bytes(ram.total))")
    }

    /// The cloud's share of the memory. The PC sends 0 when it doesn't know: then nothing.
    private var ramDetail: String? {
        guard isLive, let cloud = status.ram?.cloud, cloud > 0 else { return nil }
        return "منها للسحابة \(Fmt.bytes(cloud))"
    }

    private var netText: String {
        guard isLive, let net = status.net else { return "—" }
        return Fmt.ltr("↓ \(Fmt.speed(net.down))  ↑ \(Fmt.speed(net.up)) Mbps")
    }

    /// The network speed as VoiceOver should say it (no arrow names, no "M b p s").
    private var netSpoken: String? {
        guard isLive, let net = status.net else { return nil }
        return "تنزيل \(Fmt.speed(net.down))، رفع \(Fmt.speed(net.up)) ميجابت بالثانية"
    }

    /// "طريق الجوال": whether the phone can still reach the PC when the cloud or the program is off.
    private var linkText: String? {
        guard isLive, let link = status.phoneLink, link.known else { return nil }
        if link.isSound { return "سليم" }
        return link.guardUp ? "نفق الحارس مقطوع" : "الحارس طافي"
    }

    private var linkDetail: String? {
        guard isLive, let link = status.phoneLink, link.known, !link.isSound else { return nil }
        return "يوصل الحين عن طريق السحابة، بس لو طفت ما راح تقدر تشغّلها من الجوال."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("الكمبيوتر")
            Panel(padding: 0) {
                VStack(spacing: 0) {
                    MachineRow(symbol: "Icon/Memory", tint: Color(uiColor: .systemPurple), title: "الذاكرة",
                               value: ramText, detail: ramDetail, spokenValue: nil)
                    Hairline().padding(.leading, 62)
                    MachineRow(symbol: "Icon/Network", tint: Color(uiColor: .systemBlue), title: "الشبكة الحين",
                               value: netText, detail: nil, spokenValue: netSpoken)
                    Hairline().padding(.leading, 62)
                    MachineRow(symbol: "Icon/Computer", tint: Color(uiColor: .systemIndigo), title: "وضع الكمبيوتر",
                               value: Fmt.mode(status.mode), detail: nil, spokenValue: nil)
                    if let linkText {
                        Hairline().padding(.leading, 62)
                        MachineRow(symbol: "Icon/Phone", tint: status.phoneLink?.isSound == true ? Color(uiColor: .systemGreen) : Color(uiColor: .systemOrange),
                                   title: "طريق الجوال", value: linkText, detail: linkDetail, spokenValue: nil)
                    }
                }
            }
        }
    }
}

/// A symbol in a small coloured square, the name, and the value on the far side (under the name at accessibility sizes).
private struct MachineRow: View {
    private let symbol: String
    private let tint: Color
    private let title: String
    private let value: String
    private let detail: String?
    /// What VoiceOver says instead of `value` when the written form reads badly (arrows, "Mbps").
    private let spokenValue: String?
    @ScaledMetric(relativeTo: .body) private var square: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var typeSize

    init(symbol: String, tint: Color, title: String, value: String, detail: String?, spokenValue: String?) {
        self.symbol = symbol
        self.tint = tint
        self.title = title
        self.value = value
        self.detail = detail
        self.spokenValue = spokenValue
    }

    var body: some View {
        let large = typeSize.isAccessibilitySize

        HStack(alignment: large ? .top : .center, spacing: 14) {
            FzyGlyph(symbol, size: 17, relativeTo: .subheadline)
                .foregroundStyle(Color.white)
                .frame(width: min(square, 48), height: min(square, 48))
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)

            if large {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body)
                    valueText
                    detailText
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body)
                    detailText
                }
                Spacer(minLength: 8)
                valueText
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .frame(minHeight: 56)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spokenText)
    }

    private var valueText: some View {
        Text(value)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(Palette.inkMuted)
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.numericText())
    }

    @ViewBuilder
    private var detailText: some View {
        if let detail {
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Palette.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The value (or its spoken form), then the detail line.
    private var spokenText: String {
        let parts: [String?] = [spokenValue ?? value, detail]
        return parts.compactMap { $0 }.joined(separator: "، ")
    }
}
