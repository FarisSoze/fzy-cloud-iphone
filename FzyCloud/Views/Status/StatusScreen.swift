import SwiftUI
import UIKit

/// الرئيسية. "Is everything fine?" first (one short line), then his sections (backup, apps, control, space, photos, the PC) in the
/// order he set in Settings, without the ones he hid.
struct StatusScreen: View {
    @Environment(AppModel.self) private var model
    init() {}

    var body: some View {
        @Bindable var model = model
        let header = model.header

        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    StatusHero(state: header, glyph: heroGlyph(for: header), showsDemo: model.showsDemoBadge) {
                        await model.refresh()
                    }
                    // The PC's mode and paused photo processing, only when they are not the usual.
                    ModeBadges()
                    // The PC answers but the Fzy Cloud program on it is closed: open it from here.
                    if model.appPowerShown {
                        AppPowerCard()
                            .transition(.opacity)
                    }
                    // The cloud is off but the PC answers: start it from here.
                    if model.cloudPowerShown {
                        CloudPowerCard()
                            .transition(.opacity)
                    }
                }

                // Below the status line, his sections in his order (Settings → ترتيب الرئيسية).
                ForEach(model.homeSections) { section in
                    sectionView(section)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .refreshable { await model.refresh() }
        .background {
            GlowBackdrop(tint: header.tone.fill)
                .animation(Motion.inOut(0.6), value: header.tone)
        }
        .sheet(item: $model.homeSheet) { sheet in
            Group {
                switch sheet {
                case .apps:
                    AllAppsSheet()
                case .app(let ref):
                    AppDetailSheet(ref: ref)
                case .mode:
                    ModeSheet()
                case .backup:
                    BackupScreen()
                }
            }
            .controlSheet(model)
        }
    }

    @ViewBuilder
    private func sectionView(_ section: HomeSection) -> some View {
        switch section {
        case .backup:
            BackupPanel()
        case .apps:
            AppsGrid(tiles: model.appTiles)
        case .control:
            if model.status != nil {
                ControlSection()
            }
        case .space:
            // While the PC is not answering these are the last values it sent: said in words (and with
            // grey rings), never shown as live.
            if let status = model.status {
                CapacitySection(
                    f: status.drives.f,
                    e: status.drives.e,
                    isLive: model.isLive,
                    updated: model.lastUpdated,
                    attached: status.backup?.attached
                )
            }
        case .photos:
            if let photos = model.status?.photos {
                LibrarySection(photos: photos, isLive: model.isLive)
            }
        case .computer:
            if let status = model.status {
                ComputerSection(status: status, isLive: model.isLive)
            }
        }
    }

    /// The status mark's symbol: the tone's shape, or what is really going on when the tone is a quiet grey.
    private func heroGlyph(for header: HeaderState) -> String {
        if let error = model.statusError {
            switch error {
            case .offline: return "Status/Offline"
            case .unreachable: return "Status/Unreachable"
            case .appDown: return "Status/Paused"
            default: return header.tone.medallion
            }
        }
        if model.status?.cloudOff == true { return "Status/Paused" }
        return header.tone.medallion
    }
}

// MARK: - Hero

/// The answer to "is everything fine?": the state's shape in a quiet mark, one big sentence beside it, and what to
/// do if it can't tell. Kept short so the backup card and the first apps sit on the first screen.
struct StatusHero: View {
    private let state: HeaderState
    private let glyph: String
    private let showsDemo: Bool
    private let onRetry: () async -> Void
    @State private var retrying = false
    @Environment(\.dynamicTypeSize) private var typeSize

    init(state: HeaderState, glyph: String, showsDemo: Bool, onRetry: @escaping () async -> Void) {
        self.state = state
        self.glyph = glyph
        self.showsDemo = showsDemo
        self.onRetry = onRetry
    }

    var body: some View {
        // The mark sits beside the words; above them at accessibility sizes, where the line needs the full width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))

        VStack(alignment: .leading, spacing: 14) {
            if showsDemo {
                DemoChip()
            }

            layout {
                StatusMark(tone: state.tone, glyph: glyph, loading: state.loading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.title)
                        .font(.largeTitle.weight(.bold))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                    if let subtitle = state.subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkMuted)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if state.canRetry {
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
                .buttonStyle(QuietCapsule())
                .disabled(retrying)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, showsDemo ? 4 : 16)
        .padding(.horizontal, 4)
        .animation(Motion.out(0.3), value: state)
    }
}

/// The state's shape (tick, exclamation mark, cross…) in the state's ink on a pale disc of its colour. No sphere and
/// no glow: the shape and the sentence beside it carry the state, the colour only supports them. It settles with a
/// small bounce when the state changes (not with Reduce Motion).
struct StatusMark: View {
    private let tone: StatusTone
    private let glyph: String
    private let loading: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var scaled: CGFloat = 52
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    init(tone: StatusTone, glyph: String, loading: Bool) {
        self.tone = tone
        self.glyph = glyph
        self.loading = loading
    }

    var body: some View {
        let size = min(scaled, 76)

        ZStack {
            Circle()
                .fill(tone.fill.opacity(colorScheme == .dark ? 0.22 : 0.14))
            if loading {
                ProgressView()
            } else {
                Image(systemName: Self.symbol(for: glyph))
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(tone.ink)
                    .id(glyph)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.88).combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
        .animation(Motion.inOut(0.5), value: tone)
        .animation(reduceMotion ? Motion.gentle : Motion.indicator, value: glyph)
        .accessibilityHidden(true)
    }
}

extension StatusMark {
    /// The shape inside the mark for each status picture name.
    static func symbol(for glyph: String) -> String {
        switch glyph {
        case "Status/Good": return "checkmark"
        case "Status/Warning": return "exclamationmark"
        case "Status/Problem": return "xmark"
        case "Status/Offline": return "wifi.slash"
        case "Status/Unreachable": return "desktopcomputer"
        case "Status/Paused": return "power"
        case "Status/Stale": return "clock"
        default: return "minus"
        }
    }
}

/// "عرض تجريبي": a capsule whose menu leads back to pairing.
struct DemoChip: View {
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
            Label {
                Text("عرض تجريبي")
            } icon: {
                FzyGlyph("Icon/Demo", size: 13, relativeTo: .footnote)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(.regularMaterial, in: Capsule())
            .overlay {
                    Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("عرض تجريبي")
        .accessibilityHint("يفتح خيار الرجوع لشاشة الربط")
    }
}
