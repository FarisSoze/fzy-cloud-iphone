import SwiftUI
import UIKit

/// Pages pushed from the Home room.
enum NowRoute: Hashable {
    case backup
}

/// Home: the status sentence, the night panel (the last 24 hours and the backup), the cloud apps, then the numbers.
struct NowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var path: [NowRoute] = []
    @State private var appeared = false

    init() {}

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    NowTopBar()

                    StatusHeadline(state: model.header, glyph: headlineGlyph) {
                        await model.refresh()
                    }
                    .padding(.top, 20)

                    if model.status != nil && !model.isLive {
                        StaleNote("الأرقام تحت هي آخر ما وصل من الكمبيوتر")
                            .padding(.top, 12)
                    }

                    NavigationLink(value: NowRoute.backup) {
                        BackupGlance()
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityHint("يفتح تفاصيل النسخ الاحتياطي")
                    .padding(.top, 24)

                    SectionLabel("تطبيقات السحابة")
                        .padding(.top, 32)
                    AppPlates(tiles: model.appTiles)
                        .padding(.top, 12)

                    if let status = model.status {
                        let isLive = model.isLive
                        SectionLabel("المساحة")
                            .padding(.top, 32)
                        StorageCard(f: status.drives.f, e: status.drives.e, isLive: isLive, attached: status.backup?.attached)
                            .padding(.top, 12)

                        if let photos = status.photos {
                            SectionLabel("مكتبة الصور")
                                .padding(.top, 32)
                            LibraryCard(photos: photos, isLive: isLive)
                                .padding(.top, 12)
                        }

                        SectionLabel("الكمبيوتر")
                            .padding(.top, 32)
                        MachineCard(status: status, isLive: isLive)
                            .padding(.top, 12)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared || reduceMotion ? 0 : 8)
            }
            .background(Theme.page)
            .refreshable { await model.refresh() }
            .toolbar(.hidden, for: .navigationBar)
            .statusBarScrim()
            .navigationDestination(for: NowRoute.self) { route in
                switch route {
                case .backup:
                    BackupView()
                }
            }
            .onAppear {
                guard !appeared else { return }
                withAnimation(reduceMotion ? Animation.easeOut(duration: 0.2) : Motion.enter) {
                    appeared = true
                }
            }
        }
        .task {
            // Screenshots of the backup screen open it straight away.
            guard model.demoScreen == .backup, path.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(350))
            path = [.backup]
        }
    }

    private var headlineGlyph: String {
        if let error = model.statusError {
            switch error {
            case .offline: return "Icon/Offline"
            case .unreachable: return "Icon/StatusUnreachable"
            default: return model.header.tone.symbol
            }
        }
        if model.status?.cloudOff == true { return "Icon/StatusPaused" }
        return model.header.tone.symbol
    }
}

// MARK: - Top bar

/// The wordmark on the reading side, the demo capsule and Settings on the far side.
private struct NowTopBar: View {
    @Environment(AppModel.self) private var model

    init() {}

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image("Icon/BrandMark")
                    .resizable()
                    .scaledToFit()
                    .accessibilityIgnoresInvertColors()
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
                Text(verbatim: "Fzy Cloud")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.inkSecondary)
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 8)

            if model.showsDemoBadge {
                DemoBadge()
            }

            Button {
                model.showSettings = true
            } label: {
                FzyGlyph("Icon/Settings")
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .background(Theme.surface, in: .circle)
                    .overlay {
                        Circle().strokeBorder(Theme.hairline, lineWidth: 1)
                    }
                    .contentShape(.circle)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("الإعدادات")
        }
        .padding(.top, 8)
    }
}

/// "عرض تجريبي": a quiet capsule with the way back to pairing.
private struct DemoBadge: View {
    @Environment(AppModel.self) private var model

    init() {}

    var body: some View {
        Menu {
            Button {
                model.leaveDemo()
            } label: {
                Label {
                    Text("ارجع لشاشة الربط")
                } icon: {
                    Image("Icon/Back").flipsForRightToLeftLayoutDirection(true)
                }
            }
        } label: {
            Text("عرض تجريبي")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.accentText)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Theme.surface, in: .capsule)
                .overlay {
                    Capsule().strokeBorder(Theme.hairline, lineWidth: 1)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("عرض تجريبي")
        .accessibilityHint("يفتح خيار الرجوع لشاشة الربط")
    }
}

// MARK: - Status headline

/// The answer to "is everything fine?": the state's mark and one sentence, then when it was checked.
struct StatusHeadline: View {
    let state: HeaderState
    let glyph: String
    let onRetry: (() async -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(state: HeaderState, glyph: String, onRetry: (() async -> Void)? = nil) {
        self.state = state
        self.glyph = glyph
        self.onRetry = onRetry
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Group {
                        if state.loading {
                            ProgressView()
                        } else {
                            FzyGlyph(glyph, size: 22, relativeTo: .title2)
                                .foregroundStyle(state.tone.color)
                                .id(glyph)
                                .transition(.opacity)
                        }
                    }
                    .accessibilityHidden(true)

                    Text(state.title)
                        .font(.largeTitle.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }
                if let subtitle = state.subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if state.canRetry, let onRetry {
                AsyncActionButton("جرّب مرة ثانية", busyTitle: "يجيب الحالة…") {
                    await onRetry()
                }
            }
        }
        .animation(Motion.adaptive(reduceMotion), value: state)
        .animation(Motion.adaptive(reduceMotion), value: glyph)
    }
}

// MARK: - Night panel

/// The bright moment of Home: the last day on one clock face, and the backup in words beside it. Opens the backup page.
private struct BackupGlance: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var dialSide: CGFloat = 212

    init() {}

    var body: some View {
        let _ = model.today // "اليوم" / "أمس" roll over at midnight
        let backup = model.status?.backup
        let running = model.isBackupRunning
        let health = backup?.health(running: running) ?? .unknown

        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                headerMark(backup: backup, health: health)
                VStack(alignment: .leading, spacing: 4) {
                    Text("النسخ الاحتياطي")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSecondary)
                    Text(headline(backup: backup, health: health))
                        .font(.title3.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                    if running {
                        Text(Fmt.backupPhase(backup?.phase))
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                FzyGlyph("Icon/Forward", size: 13, relativeTo: .footnote)
                    .foregroundStyle(Theme.inkSecondary)
            }

            TimelineView(.periodic(from: .now, by: 60)) { timeline in
                NightDial(
                    now: timeline.date,
                    events: model.events,
                    lastBackup: backup?.lastFiles?.at,
                    nextBackup: backup?.next,
                    running: running,
                    live: model.isLive
                )
            }
            .frame(width: min(dialSide, 260), height: min(dialSide, 260))
            .frame(maxWidth: .infinity)

            legend(backup: backup)
        }
        .nightSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary(backup: backup, health: health, running: running))
    }

    @ViewBuilder
    private func headerMark(backup: BackupState?, health: BackupHealth) -> some View {
        if model.isBackupRunning || (backup == nil && model.status == nil && model.statusError == nil) {
            ProgressView()
        } else if backup != nil {
            FzyGlyph(health.symbol, size: 20, relativeTo: .title3)
                .foregroundStyle(health.color)
                .id(health.symbol)
                .transition(.opacity)
        } else {
            FzyGlyph("Icon/Unknown", size: 20, relativeTo: .title3)
                .foregroundStyle(Theme.neutral)
        }
    }

    private func headline(backup: BackupState?, health: BackupHealth) -> String {
        if backup != nil { return health.headline }
        if model.status == nil && model.statusError == nil { return "يجيب حالة النسخ…" }
        return "ما وصلت بيانات النسخ من الكمبيوتر"
    }

    /// The three things on the dial, in words, each with the same mark as on the dial.
    @ViewBuilder
    private func legend(backup: BackupState?) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))

        layout {
            LegendItem(title: "آخر نسخة", value: lastText(backup)) {
                FzyGlyph("Icon/NightPending", size: 12, relativeTo: .caption)
                    .foregroundStyle(Night.moon)
            }
            LegendItem(title: "الجاية", value: nextText(backup?.next)) {
                Circle()
                    .strokeBorder(Night.moon, lineWidth: 1.5)
                    .frame(width: 9, height: 9)
            }
            LegendItem(title: "آخر 24 ساعة", value: eventsText) {
                Circle()
                    .fill(Night.good)
                    .frame(width: 7, height: 7)
            }
        }
    }

    private func lastText(_ backup: BackupState?) -> String {
        guard let backup else { return "—" }
        return backup.lastFiles?.at == nil ? "ما فيه للحين" : Fmt.relative(backup.lastFiles?.at)
    }

    /// The next nightly run, only while it is still ahead: a time that has already passed would look live.
    private func nextText(_ next: Date?) -> String {
        guard let next, next > Date() else { return "—" }
        return Fmt.relative(next)
    }

    private var recentCount: Int {
        let start = Date().addingTimeInterval(-86_400)
        return model.events.filter { event in
            guard let time = event.time else { return false }
            return time > start
        }.count
    }

    private var eventsText: String {
        let count = recentCount
        if count == 0 { return "ما فيه أحداث" }
        return Fmt.counted(count, one: "حدث واحد", two: "حدثين", few: "أحداث", many: "حدث")
    }

    private func spokenSummary(backup: BackupState?, health: BackupHealth, running: Bool) -> String {
        var parts = ["النسخ الاحتياطي", headline(backup: backup, health: health)]
        if running { parts.append(Fmt.backupPhase(backup?.phase)) }
        if backup != nil {
            parts.append("آخر نسخة \(lastText(backup))")
            let next = nextText(backup?.next)
            if next != "—" { parts.append("النسخة الجاية \(next)") }
        }
        parts.append("آخر 24 ساعة: \(eventsText)")
        if !model.isLive && model.status != nil { parts.append("آخر حالة وصلت") }
        return parts.joined(separator: "، ")
    }
}

private struct LegendItem<Mark: View>: View {
    let title: String
    let value: String
    let mark: Mark

    init(title: String, value: String, @ViewBuilder mark: () -> Mark) {
        self.title = title
        self.value = value
        self.mark = mark()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                mark
                    .frame(width: 14, height: 14)
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
            }
            Text(value)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Apps

/// The four cloud apps as plates: two by two, one per row at accessibility text sizes. Plain rows, not a lazy grid,
/// so every plate stays in the accessibility tree.
private struct AppPlates: View {
    let tiles: [AppTileInfo]
    @Environment(\.dynamicTypeSize) private var typeSize

    init(tiles: [AppTileInfo]) {
        self.tiles = tiles
    }

    var body: some View {
        let perRow = typeSize.isAccessibilitySize ? 1 : 2

        VStack(spacing: 12) {
            ForEach(Array(stride(from: 0, to: tiles.count, by: perRow)), id: \.self) { start in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(tiles[start..<min(start + perRow, tiles.count)]) { tile in
                        AppPlate(tile: tile)
                    }
                }
            }
        }
    }
}

private struct AppPlate: View {
    let tile: AppTileInfo

    init(tile: AppTileInfo) {
        self.tile = tile
    }

    var body: some View {
        let app = tile.app

        Button {
            AppLauncher.open(app, web: tile.url)
        } label: {
            HStack(spacing: 12) {
                AppIconImage(name: app.imageName, size: 44)
                    .opacity(tile.state == .cloudOff ? 0.45 : 1)
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(tile.state.color)
                            .frame(width: 6, height: 6)
                        Text(tile.state.plateText)
                            .font(.footnote)
                            .foregroundStyle(Theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(Theme.surface, in: .rect(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            }
            .contentShape(.rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 16, style: .continuous))
        .contextMenu {
            if let url = tile.url {
                Button {
                    AppLauncher.open(url)
                } label: {
                    Label("افتح في Safari", image: "Icon/Browser")
                }
                Button {
                    AppLauncher.copyLink(url)
                } label: {
                    Label("انسخ الرابط", image: "Icon/Copy")
                }
            }
            if !tile.installed {
                Button {
                    AppLauncher.openStore(app)
                } label: {
                    Label("نزّل التطبيق", image: "Icon/DownloadApp")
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
}

// MARK: - Storage

private struct StorageCard: View {
    let f: DriveInfo?
    let e: DriveInfo?
    let isLive: Bool
    let attached: Bool?

    init(f: DriveInfo?, e: DriveInfo?, isLive: Bool, attached: Bool?) {
        self.f = f
        self.e = e
        self.isLive = isLive
        self.attached = attached
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            DriveMeterRow(name: "قرص السحابة", letter: "F", info: f, isLive: isLive, attached: nil)
            Hairline()
            DriveMeterRow(name: "قرص النسخ", letter: "E", info: e, isLive: isLive, attached: attached)
        }
        .surface()
    }
}

/// One drive: name, used of total, a meter and what is free.
private struct DriveMeterRow: View {
    let name: String
    let letter: String
    let info: DriveInfo?
    /// False while the PC is not answering: a grey meter, and VoiceOver says it is the last value.
    let isLive: Bool
    /// Drive E as the backup sees it; tells "unplugged" apart from "no numbers".
    let attached: Bool?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(name: String, letter: String, info: DriveInfo?, isLive: Bool, attached: Bool?) {
        self.name = name
        self.letter = letter
        self.info = info
        self.isLive = isLive
        self.attached = attached
    }

    /// "مو موصول" only when the backup also says drive E is unplugged (the PC can send no numbers for a drive that is
    /// there), otherwise "مو متاح".
    private var missingText: String { letter == "E" && attached == false ? "مو موصول" : "مو متاح" }

    private var amountText: String {
        guard let info, info.total != nil else { return missingText }
        return Fmt.ltr("\(Fmt.bytes(info.usedBytes)) / \(Fmt.bytes(info.total))")
    }

    private var spokenText: String {
        guard let info, info.total != nil else { return "\(name) \(letter)، \(missingText)" }
        return "\(name) \(letter)، مستخدم \(Fmt.bytes(info.usedBytes)) من \(Fmt.bytes(info.total))، فاضي \(Fmt.bytes(info.freeBytes))"
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        VStack(alignment: .leading, spacing: 10) {
            layout {
                Text(verbatim: "\(name) (\(letter))")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                if !typeSize.isAccessibilitySize {
                    Spacer(minLength: 8)
                }
                Text(amountText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
            }
            if let fraction = info?.fraction {
                CapacityMeter(fraction: fraction, tint: isLive ? (info?.tint ?? Theme.accent) : Theme.neutral)
            }
            if let free = info?.freeBytes {
                Text("فاضي \(Fmt.bytes(free))")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isLive ? spokenText : spokenText + "، آخر قيمة وصلت")
    }
}

// MARK: - Photo library

private struct LibraryCard: View {
    let photos: PhotoStats
    let isLive: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(photos: PhotoStats, isLive: Bool) {
        self.photos = photos
        self.isLive = isLive
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))

        layout {
            FigureView(value: Fmt.count(photos.photos), label: "صورة", stale: !isLive)
            FigureView(value: Fmt.count(photos.videos), label: "فيديو", stale: !isLive)
            FigureView(value: Fmt.bytes(photos.bytes), label: "حجم المكتبة", stale: !isLive)
        }
        .surface(padding: 20)
    }
}

// MARK: - The PC

/// Memory, network, app updates and the PC's mode, as quiet readouts.
private struct MachineCard: View {
    let status: CloudStatus
    /// False while the PC is not answering: memory and network "now" are then unknown.
    let isLive: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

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

    var body: some View {
        let memory = Readout(title: "الذاكرة", value: ramText, detail: ramDetail)
        let network = Readout(title: "الشبكة الحين", value: netText, detail: nil, spokenValue: netSpoken)
        let updates = Readout(
            title: "تحديثات للتطبيقات",
            value: status.updates > 0 ? String(status.updates) : "ما فيه",
            detail: nil
        )
        let mode = Readout(title: "وضع الكمبيوتر", value: Fmt.mode(status.mode), detail: nil)

        VStack(alignment: .leading, spacing: 16) {
            if typeSize.isAccessibilitySize {
                memory
                Hairline()
                network
                Hairline()
                updates
                Hairline()
                mode
            } else {
                HStack(alignment: .top, spacing: 16) {
                    memory
                    network
                }
                Hairline()
                HStack(alignment: .top, spacing: 16) {
                    updates
                    mode
                }
            }
        }
        .surface()
    }
}

private struct Readout: View {
    let title: String
    let value: String
    let detail: String?
    /// What VoiceOver says instead of `value` when the written form reads badly (arrows, "Mbps").
    let spokenValue: String?

    init(title: String, value: String, detail: String?, spokenValue: String? = nil) {
        self.title = title
        self.value = value
        self.detail = detail
        self.spokenValue = spokenValue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(Theme.inkSecondary)
            Text(value)
                .font(.body.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.numericText())
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue([spokenValue ?? value, detail].compactMap { $0 }.joined(separator: "، "))
    }
}

#Preview("الرئيسية") {
    NowView()
        .environment(AppModel(arguments: ["-demo"]))
        .environment(\.layoutDirection, .rightToLeft)
}
