import SwiftUI
import UIKit

/// الرئيسية: status header, app tiles, backup, storage, photos and a small footer.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    private let backupAnchor = "home-backup-card"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        StatusHeader(state: model.header) {
                            Task { await model.refresh() }
                        }

                        AppsSection(tiles: model.appTiles)

                        BackupCard()
                            .id(backupAnchor)

                        if let status = model.status {
                            let isLive = model.isLive
                            // While the PC is not answering these are the last values it sent: shown faded, never as live.
                            Group {
                                StorageSection(f: status.drives.f, e: status.drives.e)
                                if let photos = status.photos {
                                    PhotosSection(photos: photos)
                                }
                                HomeFooter(status: status, isLive: isLive)
                            }
                            .opacity(isLive ? 1 : 0.55)
                        }
                    }
                    .padding(.horizontal, 20)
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
    /// The state's shape, so it reads without colour too.
    var symbol: String {
        switch self {
        case .good: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.circle.fill"
        case .bad: return "xmark.circle.fill"
        case .neutral: return "minus.circle.fill"
        }
    }
}

struct StatusHeader: View {
    let state: HeaderState
    var onRetry: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 16))

        VStack(alignment: .leading, spacing: 12) {
            layout {
                Image("BrandMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: state.tone.symbol)
                            .font(.title3)
                            .foregroundStyle(state.tone.color)
                            .contentTransition(.symbolEffect(.replace))
                            .accessibilityHidden(true)
                        Text(state.title)
                            .font(.title2.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                            .contentTransition(.opacity)
                    }
                    if let subtitle = state.subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)

            if state.canRetry, let onRetry {
                Button("جرّب مرة ثانية", action: onRetry)
                    .buttonStyle(.bordered)
                    .cardButtonShape()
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

    private var columns: [GridItem] {
        let column = GridItem(.flexible(), spacing: 12)
        return typeSize.isAccessibilitySize ? [column] : [column, column]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("التطبيقات")
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(tiles) { tile in
                    AppTile(tile: tile)
                }
            }
        }
    }
}

extension TileState {
    /// Spoken by VoiceOver after the app's name.
    var spokenText: String {
        switch self {
        case .up: return "شغّال"
        case .down: return "واقف"
        case .unknown: return "حالته مو معروفة"
        case .cloudOff: return "السحابة طافية بطلبك"
        case .backupPause: return "واقف مؤقتاً للنسخ"
        }
    }

    /// Written under the name when it matters, so a stopped app never relies on the dot's colour alone.
    var caption: String? {
        switch self {
        case .up, .unknown: return nil
        case .down: return "واقف"
        case .cloudOff: return "طافي"
        case .backupPause: return "واقف مؤقتاً للنسخ"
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

    var body: some View {
        let app = tile.app

        Button {
            AppLauncher.open(app, web: tile.url)
        } label: {
            VStack(spacing: 12) {
                AppIconImage(name: app.imageName, size: 60)
                    .opacity(tile.state == .cloudOff ? 0.45 : 1)
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        TileIndicator(state: tile.state)
                        Text(app.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    if let caption = tile.state.caption {
                        Text(caption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 120)
            .padding(.vertical, 6)
            .background(Color.cardBackground, in: .rect(cornerRadius: 22, style: .continuous))
            .contentShape(.rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 22, style: .continuous))
        .contextMenu {
            if let url = tile.url {
                Button("افتح في Safari", systemImage: "safari") {
                    AppLauncher.open(url)
                }
                Button("نسخ الرابط", systemImage: "doc.on.doc") {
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
    }
}

/// The small state mark on a tile: a dot, or a symbol when the app is down (and for every state when
/// "Differentiate Without Colour" is on).
private struct TileIndicator: View {
    let state: TileState
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    private var symbol: String? {
        switch state {
        case .down: return "xmark.circle.fill"
        case .up: return differentiateWithoutColor ? "checkmark.circle.fill" : nil
        case .unknown: return differentiateWithoutColor ? "minus.circle.fill" : nil
        case .cloudOff, .backupPause: return differentiateWithoutColor ? "pause.circle.fill" : nil
        }
    }

    var body: some View {
        if let symbol {
            Image(systemName: symbol)
                .font(.caption)
                .foregroundStyle(state.color)
                .accessibilityHidden(true)
        } else {
            StatusDot(color: state.color, size: 7)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("التخزين")
            Card(spacing: 16) {
                StorageRow(name: "قرص السحابة", letter: "F", info: f)
                Divider()
                StorageRow(name: "قرص النسخ", letter: "E", info: e)
            }
        }
    }
}

struct StorageRow: View {
    let name: String
    let letter: String
    let info: DriveInfo?

    /// Drive E without data is the backup drive unplugged (the backup card's word for it).
    private var missingText: String { letter == "E" ? "مو موصول" : "مو متاح" }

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
            // One line when it fits; at large text sizes the amount moves under the name instead of breaking.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    nameLabel
                    Spacer(minLength: 8)
                    amountLabel
                }
                VStack(alignment: .leading, spacing: 4) {
                    nameLabel
                    amountLabel
                }
            }
            if let fraction = info?.fraction {
                CapacityBar(fraction: fraction, tint: info?.tint ?? .accentColor)
            }
            if let free = info?.freeBytes {
                Text("فاضي \(Fmt.bytes(free))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var nameLabel: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(name)
                .font(.subheadline.weight(.semibold))
            Text(verbatim: letter)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(.quaternary, in: .capsule)
        }
    }

    private var amountLabel: some View {
        Text(amountText)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(.secondary)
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
                    StatColumn(value: Fmt.count(photos.photos), label: "صورة")
                    if !stacked { Divider().frame(height: 36) }
                    StatColumn(value: Fmt.count(photos.videos), label: "فيديو")
                    if !stacked { Divider().frame(height: 36) }
                    StatColumn(value: Fmt.bytes(photos.bytes), label: "حجم المكتبة")
                }
            }
        }
    }
}

struct StatColumn: View {
    let value: String
    let label: String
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
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: large ? .leading : .center)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Footer

struct HomeFooter: View {
    let status: CloudStatus
    /// False while the PC is not answering: memory and network "now" are then unknown.
    let isLive: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var columns: [GridItem] {
        let column = GridItem(.flexible(), spacing: 12, alignment: .topLeading)
        return typeSize.isAccessibilitySize ? [column] : [column, column]
    }

    private var ramText: String {
        guard isLive, let ram = status.ram, ram.used != nil || ram.total != nil else { return "—" }
        return Fmt.ltr("\(Fmt.bytes(ram.used)) / \(Fmt.bytes(ram.total))")
    }

    private var ramDetail: String? {
        guard isLive, let cloud = status.ram?.cloud else { return nil }
        return "السحابة \(Fmt.bytes(cloud))"
    }

    private var netText: String {
        guard isLive, let net = status.net else { return "—" }
        return Fmt.ltr("↓ \(Fmt.speed(net.down))  ↑ \(Fmt.speed(net.up)) Mbps")
    }

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
            FooterItem(symbol: "memorychip", title: "الذاكرة", value: ramText, detail: ramDetail)
            FooterItem(symbol: "arrow.up.arrow.down", title: "الشبكة الحين", value: netText, detail: nil)
            FooterItem(
                symbol: "arrow.down.circle",
                title: "تحديثات جاهزة",
                value: status.updates > 0 ? String(status.updates) : "ما فيه",
                detail: nil
            )
            FooterItem(symbol: "desktopcomputer", title: "وضع الكمبيوتر", value: Fmt.mode(status.mode), detail: nil)
        }
        .padding(16)
        .background(Color.cardBackground.opacity(0.6), in: .rect(cornerRadius: 22, style: .continuous))
    }
}

struct FooterItem: View {
    let symbol: String
    let title: String
    let value: String
    let detail: String?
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
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .lineLimit(large ? nil : 1)
                    .minimumScaleFactor(large ? 1 : 0.75)
                    .contentTransition(.numericText())
                if let detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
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
