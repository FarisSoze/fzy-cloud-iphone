import SwiftUI
import UIKit

extension TileState {
    /// Under the app's name, always written out, so a stopped app never relies on colour alone.
    /// (The names are feminine plurals: الصور، الملفات، كلمات السر، الأوراق.)
    var caption: String {
        switch self {
        case .up: return "شغّالة"
        case .down: return "واقفة"
        case .unknown: return "حالتها مو معروفة"
        case .cloudOff: return "السحابة طافية بطلبك"
        case .backupPause: return "واقفة مؤقتاً للنسخ"
        }
    }

    var dot: Color {
        switch self {
        case .up: return Palette.good
        case .down: return Palette.bad
        case .backupPause: return Palette.warn
        case .unknown, .cloudOff: return Palette.idle
        }
    }

    var ink: Color {
        switch self {
        case .up: return Palette.inkGood
        case .down: return Palette.inkBad
        case .backupPause: return Palette.inkWarn
        case .unknown, .cloudOff: return Palette.inkMuted
        }
    }
}

/// The four cloud apps as large tiles, two by two (one per row at accessibility text sizes).
/// Plain stacks, not a lazy grid, so every tile stays in the accessibility tree.
struct AppsGrid: View {
    private let tiles: [AppTileInfo]
    @Environment(\.dynamicTypeSize) private var typeSize

    init(tiles: [AppTileInfo]) {
        self.tiles = tiles
    }

    var body: some View {
        let perRow = typeSize.isAccessibilitySize ? 1 : 2

        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("التطبيقات")
            VStack(spacing: 12) {
                ForEach(Array(stride(from: 0, to: tiles.count, by: perRow)), id: \.self) { start in
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(tiles[start..<min(start + perRow, tiles.count)]) { tile in
                            AppCard(tile: tile)
                        }
                    }
                }
            }
        }
    }
}

/// One app: its icon, its name and its state. Opens the app's sheet (state, update, restart, open); the long press
/// still opens the app itself, its website or its App Store page.
private struct AppCard: View {
    private let tile: AppTileInfo
    @Environment(AppModel.self) private var model

    init(tile: AppTileInfo) {
        self.tile = tile
    }

    var body: some View {
        let app = tile.app
        let managed = model.managedApp(for: AppRef(cloudApp: app, project: nil))

        Button {
            model.homeSheet = .app(AppRef(cloudApp: app, project: nil))
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    TileIcon(name: app.imageName, size: 48)
                        .opacity(tile.state == .cloudOff ? 0.45 : 1)
                    Spacer(minLength: 8)
                    if managed?.isBusy == true {
                        InlineSpinner()
                    } else if managed?.update == true {
                        UpdateBadge()
                            .accessibilityHidden(true)
                    } else {
                        FzyGlyph("Icon/Forward", size: 13, relativeTo: .footnote)
                            .foregroundStyle(Palette.inkMuted)
                            .accessibilityHidden(true)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.title)
                        .font(.headline)
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Circle()
                            .fill(tile.state.dot)
                            .frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                        Text(tile.state.caption)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(tile.state.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                PanelBackground(cornerRadius: 24)
            }
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressScale())
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contextMenu {
            Button {
                AppLauncher.open(app, web: tile.url)
            } label: {
                Label("افتح \(app.title)", image: "Icon/OpenApp")
            }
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
        .accessibilityLabel("\(app.title)، \(tile.state.caption)\(managed?.update == true ? "، فيه تحديث" : "")")
        .accessibilityHint("يفتح الحالة والتحديث وإعادة التشغيل")
        // The long-press actions, reachable with VoiceOver too (the Actions rotor).
        .accessibilityActions {
            Button(tile.installed ? "افتح تطبيق \(app.appName)" : "افتح \(app.title)") {
                AppLauncher.open(app, web: tile.url)
            }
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
