import SwiftUI
import UIKit

/// الرئيسية: status header, app icons, backup, storage, photos and a small footer.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    private let backupAnchor = "home-backup-card"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        StatusHeader(state: model.header) {
                            await model.refresh()
                        }

                        AppsSection(tiles: model.appTiles)

                        BackupCard()
                            .id(backupAnchor)

                        if let status = model.status {
                            // While the PC is not answering these are the last values it sent: said in words (and with
                            // grey bars), at full contrast, never as live.
                            let isLive = model.isLive
                            StorageSection(
                                f: status.drives.f,
                                e: status.drives.e,
                                isLive: isLive,
                                updated: model.lastUpdated,
                                attached: status.backup?.attached
                            )
                            if let photos = status.photos {
                                PhotosSection(photos: photos, isLive: isLive)
                            }
                            HomeFooter(status: status, isLive: isLive)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 36)
                }
                .background(Color.groupedBackground)
                .refreshable { await model.refresh() }
                .navigationTitle("الرئيسية")
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            model.showSettings = true
                        } label: {
                            Label("الإعدادات", systemImage: "gearshape")
                        }
                    }
                    if model.showsDemoBadge {
                        ToolbarItem(placement: .topBarLeading) {
                            DemoBadge()
                        }
                    }
                }
                .task {
                    guard model.demoScreen == .backup else { return }
                    try? await Task.sleep(for: .milliseconds(450))
                    proxy.scrollTo(backupAnchor, anchor: .top)
                }
            }
        }
    }
}

// MARK: - Header

extension StatusTone {
    /// The state's shape, so it reads without colour too (the same shapes as in Events and the banners).
    var symbol: String {
        switch self {
        case .good: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .bad: return "xmark.octagon.fill"
        case .neutral: return "minus.circle.fill"
        }
    }
}

struct StatusHeader: View {
    let state: HeaderState
    var onRetry: (() async -> Void)?
    @State private var retrying = false
    /// The status symbol leads the header and grows with Dynamic Type.
    @ScaledMetric(relativeTo: .largeTitle) private var glyphSize: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Written out so the view never depends on a synthesized initializer (like BackupCard).
    init(state: HeaderState, onRetry: (() async -> Void)? = nil) {
        self.state = state
        self.onRetry = onRetry
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 16))

        VStack(alignment: .leading, spacing: 12) {
            layout {
                Group {
                    if state.loading {
                        ProgressView()
                            .controlSize(.large)
                    } else {
                        Image(systemName: state.tone.symbol)
                            .font(.system(size: glyphSize))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, state.tone.color)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .frame(width: glyphSize, height: glyphSize)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 6) {
                    Text(state.title)
                        .font(.title.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                    if let subtitle = state.subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Color.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)

            if state.canRetry, let onRetry {
                // A spinner until the answer (or the 20 s timeout) is in, so a tap never looks dead.
                Button {
                    guard !retrying else { return }
                    retrying = true
                    Task {
                        await onRetry()
                        retrying = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        if retrying {
                            ProgressView()
                        }
                        Text(retrying ? "يجيب الحالة…" : "جرّب مرة ثانية")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .cardButtonShape()
                .disabled(retrying)
            }
        }
        .padding(.top, 8)
        .animation(.smooth, value: state)
    }
}

// MARK: - Apps

struct AppsSection: View {
    let tiles: [AppTileInfo]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // One row of four icons, like a row on the Home Screen; two rows of two at accessibility text sizes.
        // Plain rows, not a lazy grid, so every tile stays in the accessibility tree.
        let perRow = typeSize.isAccessibilitySize ? 2 : 4

        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("التطبيقات")
            VStack(spacing: 16) {
                ForEach(Array(stride(from: 0, to: tiles.count, by: perRow)), id: \.self) { start in
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(tiles[start..<min(start + perRow, tiles.count)]) { tile in
                            AppTile(tile: tile)
                        }
                    }
                }
            }
        }
    }
}

extension TileState {
    /// Spoken by VoiceOver after the app's name (the names are feminine plurals: الصور، الملفات، كلمات السر، الأوراق).
    var spokenText: String {
        switch self {
        case .up: return "شغّالة"
        case .down: return "واقفة"
        case .unknown: return "حالتها مو معروفة"
        case .cloudOff: return "السحابة طافية بطلبك"
        case .backupPause: return "واقفة مؤقتاً للنسخ"
        }
    }

    /// Written under the name when it matters, so a stopped app never relies on the badge's colour alone.
    var caption: String? {
        switch self {
        case .up, .unknown: return nil
        case .down: return "واقفة"
        case .cloudOff: return "طافية"
        case .backupPause: return "واقفة مؤقتاً للنسخ"
        }
    }

    var color: Color {
        switch self {
        case .up: return .statusGreen
        case .down: return .statusRed
        case .unknown, .cloudOff, .backupPause: return Color(uiColor: .systemGray)
        }
    }
}

struct AppTile: View {
    let tile: AppTileInfo
    /// The badge on the icon grows with Dynamic Type.
    @ScaledMetric(relativeTo: .footnote) var badgeSize: CGFloat = 18

    var body: some View {
        let app = tile.app

        Button {
            AppLauncher.open(app, web: tile.url)
        } label: {
            VStack(spacing: 8) {
                AppIconImage(name: app.imageName, size: 62)
                    .opacity(tile.state == .cloudOff ? 0.45 : 1)
                    .overlay(alignment: .topTrailing) {
                        badge
                    }
                Text(app.title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                if let caption = tile.state.caption {
                    Text(caption)
                        .font(.caption2)
                        .foregroundStyle(Color.secondaryText)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .contentShape(.rect)
        }
        .buttonStyle(PressableButtonStyle())
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 16, style: .continuous))
        .contextMenu {
            if let url = tile.url {
                Button("افتح في Safari", systemImage: "safari") {
                    AppLauncher.open(url)
                }
                Button("انسخ الرابط", systemImage: "doc.on.doc") {
                    AppLauncher.copyLink(url)
                }
            }
            if !tile.installed {
                Button("نزّل التطبيق", systemImage: "arrow.down.app") {
                    AppLauncher.openStore(app)
                }
            }
        }
        .accessibilityLabel("\(app.title)، \(tile.state.spokenText)")
        .accessibilityHint(tile.installed ? "يفتح تطبيق \(app.appName)" : tile.url != nil ? "يفتح الموقع في Safari" : "يفتح صفحة التطبيق في App Store")
        // The long-press actions, reachable with VoiceOver too (the Actions rotor).
        .accessibilityActions {
            if let url = tile.url {
                Button("افتح في Safari") {
                    AppLauncher.open(url)
                }
                Button("انسخ الرابط") {
                    AppLauncher.copyLink(url)
                }
            }
            if !tile.installed {
                Button("نزّل التطبيق") {
                    AppLauncher.openStore(app)
                }
            }
        }
    }

    /// A small mark on the icon, only when something is off: the app stopped, or paused for the nightly backup.
    @ViewBuilder
    private var badge: some View {
        if let symbol = badgeSymbol {
            Image(systemName: symbol)
                .font(.system(size: badgeSize, weight: .semibold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, tile.state.color)
                .background {
                    // A ring of the page colour, so the badge stands clear of the icon.
                    Circle()
                        .fill(Color.groupedBackground)
                        .padding(-2)
                }
                .padding(-5)
                .accessibilityHidden(true)
        }
    }

    private var badgeSymbol: String? {
        switch tile.state {
        case .down: return "xmark.circle.fill"
        case .backupPause: return "pause.circle.fill"
        case .up, .unknown, .cloudOff: return nil
        }
    }
}

// MARK: - Storage

extension DriveInfo {
    /// Bar colour, the same on Home and in the report: amber from 80 % full, red from 90 %.
    var tint: Color {
        let fraction = self.fraction ?? 0
        if fraction >= 0.9 { return .statusRed }
        if fraction >= 0.8 { return .statusAmber }
        return .accentColor
    }
}

struct StorageSection: View {
    let f: DriveInfo?
    let e: DriveInfo?
    /// False while the PC is not answering: the numbers are the last ones it sent.
    var isLive = true
    /// When those numbers arrived.
    var updated: Date? = nil
    /// Drive E as the backup card sees it (`backup.attached`).
    var attached: Bool? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("التخزين")
            if !isLive {
                Label("هذي آخر أرقام وصلت من الكمبيوتر، \(Fmt.relative(updated))", systemImage: "clock.arrow.circlepath")
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
                    .padding(.horizontal, 4)
            }
            Card(spacing: 16) {
                StorageRow(name: "قرص السحابة", letter: "F", info: f, isLive: isLive)
                Divider()
                StorageRow(name: "قرص النسخ", letter: "E", info: e, isLive: isLive, attached: attached)
            }
        }
    }
}

struct StorageRow: View {
    let name: String
    let letter: String
    let info: DriveInfo?
    /// False while the PC is not answering: a grey bar, and VoiceOver says it is the last value.
    var isLive = true
    /// Drive E as the backup card sees it; tells "unplugged" apart from "no numbers".
    var attached: Bool? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    /// No numbers for the drive: "مو موصول" only when the backup card also says drive E is unplugged (the PC can send no
    /// numbers for a drive that is there), otherwise "مو متاح".
    private var missingText: String { letter == "E" && attached == false ? "مو موصول" : "مو متاح" }

    private var amountText: String {
        guard let info, info.total != nil else { return missingText }
        return Fmt.ltr("\(Fmt.bytes(info.usedBytes)) / \(Fmt.bytes(info.total))")
    }

    private var accessibilityText: String {
        guard let info, info.total != nil else { return "\(name) \(letter)، \(missingText)" }
        return "\(name) \(letter)، مستخدم \(Fmt.bytes(info.usedBytes)) من \(Fmt.bytes(info.total))، فاضي \(Fmt.bytes(info.freeBytes))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // One line; at accessibility text sizes the amount moves under the name instead of breaking.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    nameLabel
                    amountLabel
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    nameLabel
                    Spacer(minLength: 8)
                    amountLabel
                }
            }
            if let fraction = info?.fraction {
                CapacityBar(fraction: fraction, tint: isLive ? (info?.tint ?? .accentColor) : Color(uiColor: .systemGray3))
            }
            if let free = info?.freeBytes {
                Text("فاضي \(Fmt.bytes(free))")
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isLive ? accessibilityText : accessibilityText + "، آخر قيمة وصلت")
    }

    /// "قرص السحابة (F)", written the same way as on the backup card and in the report.
    private var nameLabel: some View {
        Text(verbatim: "\(name) (\(letter))")
            .font(.subheadline.weight(.semibold))
    }

    private var amountLabel: some View {
        Text(amountText)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Color.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.numericText())
    }
}

struct CapacityBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        let value = min(max(fraction, 0), 1)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(tint.gradient)
                    .frame(width: value > 0 ? max(proxy.size.width * value, 8) : 0)
            }
        }
        .frame(height: 8)
        .animation(.smooth, value: value)
        .accessibilityHidden(true)
    }
}

// MARK: - Photos

struct PhotosSection: View {
    let photos: PhotoStats
    /// False while the PC is not answering: VoiceOver says these are the last numbers that arrived.
    var isLive = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 0))

        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("الصور")
            Card(spacing: 14) {
                layout {
                    StatColumn(value: Fmt.count(photos.photos), label: "صورة", stale: !isLive)
                    if !stacked { Divider().frame(height: 36) }
                    StatColumn(value: Fmt.count(photos.videos), label: "فيديو", stale: !isLive)
                    if !stacked { Divider().frame(height: 36) }
                    StatColumn(value: Fmt.bytes(photos.bytes), label: "حجم المكتبة", stale: !isLive)
                }
            }
        }
    }
}

struct StatColumn: View {
    let value: String
    let label: String
    /// The last value that arrived (the PC isn't answering); said by VoiceOver.
    var stale = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        VStack(alignment: large ? .leading : .center, spacing: 4) {
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .lineLimit(large ? nil : 1)
                .minimumScaleFactor(large ? 1 : 0.7)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: large ? .leading : .center)
        .accessibilityElement(children: .combine)
        .accessibilityValue(stale ? "آخر قيمة وصلت" : "")
    }
}

// MARK: - Footer

struct HomeFooter: View {
    let status: CloudStatus
    /// False while the PC is not answering: memory and network "now" are then unknown.
    let isLive: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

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

    var body: some View {
        let memoryItem = FooterItem(symbol: "memorychip", title: "الذاكرة", value: ramText, detail: ramDetail)
        let networkItem = FooterItem(
            symbol: "arrow.up.arrow.down",
            title: "الشبكة الحين",
            value: netText,
            detail: nil,
            spokenValue: netSpoken
        )
        let updatesItem = FooterItem(
            symbol: "arrow.down.circle",
            title: "تحديثات للتطبيقات",
            value: status.updates > 0 ? String(status.updates) : "ما فيه",
            detail: nil
        )
        let modeItem = FooterItem(symbol: "desktopcomputer", title: "وضع الكمبيوتر", value: Fmt.mode(status.mode), detail: nil)

        // Two items per row; one per row at accessibility text sizes.
        VStack(alignment: .leading, spacing: 16) {
            if typeSize.isAccessibilitySize {
                memoryItem
                networkItem
                updatesItem
                modeItem
            } else {
                HStack(alignment: .top, spacing: 12) {
                    memoryItem
                    networkItem
                }
                HStack(alignment: .top, spacing: 12) {
                    updatesItem
                    modeItem
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBackground.opacity(0.6), in: .rect(cornerRadius: CardStyle.radius, style: .continuous))
    }
}

struct FooterItem: View {
    let symbol: String
    let title: String
    let value: String
    let detail: String?
    /// What VoiceOver says instead of `value` when the written form reads badly (arrows, "Mbps").
    var spokenValue: String? = nil
    /// Grows with Dynamic Type, like the symbol in it.
    @ScaledMetric(relativeTo: .footnote) var iconWidth: CGFloat = 18
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(Color.secondaryText)
                Text(value)
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .lineLimit(large ? nil : 1)
                    .minimumScaleFactor(large ? 1 : 0.75)
                    .contentTransition(.numericText())
                if let detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(Color.secondaryText)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spokenText)
    }

    /// What VoiceOver says after the title: the value (or its spoken form), then the detail line.
    private var spokenText: String {
        let parts: [String?] = [spokenValue ?? value, detail]
        return parts.compactMap { $0 }.joined(separator: "، ")
    }
}

// MARK: - Demo capsule

struct DemoBadge: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Menu {
            Button("ارجع لشاشة الربط", systemImage: "arrow.uturn.backward") {
                model.leaveDemo()
            }
        } label: {
            if #available(iOS 26, *) {
                // The toolbar already draws a glass capsule around its items.
                Text("عرض تجريبي")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            } else {
                Text("عرض تجريبي")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.14), in: .capsule)
            }
        }
        .accessibilityLabel("عرض تجريبي")
        .accessibilityHint("يفتح خيار الرجوع لشاشة الربط")
    }
}

#Preview("الرئيسية") {
    HomeView()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
