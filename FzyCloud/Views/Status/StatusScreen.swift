import SwiftUI
import UIKit

/// الرئيسية. One question per band, in the order he asks them: is everything fine? did the backup run? then his apps,
/// the space left, the photo library and the PC itself.
struct StatusScreen: View {
    @Environment(AppModel.self) private var model
    private let backupAnchor = "status-backup-panel"

    init() {}

    var body: some View {
        @Bindable var model = model
        let header = model.header

        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    VStack(spacing: 16) {
                        StatusHero(state: header, glyph: heroGlyph(for: header), showsDemo: model.showsDemoBadge) {
                            await model.refresh()
                        }
                        // The PC's mode and paused photo processing, only when they are not the usual.
                        ModeBadges()
                    }

                    BackupPanel()
                        .id(backupAnchor)

                    AppsGrid(tiles: model.appTiles)

                    if model.status != nil {
                        ControlSection()
                    }

                    if let status = model.status {
                        // While the PC is not answering these are the last values it sent: said in words (and with
                        // grey rings), never shown as live.
                        let isLive = model.isLive
                        CapacitySection(
                            f: status.drives.f,
                            e: status.drives.e,
                            isLive: isLive,
                            updated: model.lastUpdated,
                            attached: status.backup?.attached
                        )
                        if let photos = status.photos {
                            LibrarySection(photos: photos, isLive: isLive)
                        }
                        ComputerSection(status: status, isLive: isLive)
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
            .task {
                guard model.demoScreen == .backup else { return }
                try? await Task.sleep(for: .milliseconds(450))
                proxy.scrollTo(backupAnchor, anchor: .top)
            }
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
                }
            }
            .controlSheet(model)
        }
    }

    /// The orb's symbol: the tone's shape, or what is really going on when the tone is a quiet grey.
    private func heroGlyph(for header: HeaderState) -> String {
        if let error = model.statusError {
            switch error {
            case .offline: return "Status/Offline"
            case .unreachable: return "Status/Unreachable"
            default: return header.tone.medallion
            }
        }
        if model.status?.cloudOff == true { return "Status/Paused" }
        return header.tone.medallion
    }
}

// MARK: - Hero

/// The answer to "is everything fine?": a lit orb, one big sentence, and what to do if it can't tell.
struct StatusHero: View {
    private let state: HeaderState
    private let glyph: String
    private let showsDemo: Bool
    private let onRetry: () async -> Void
    @State private var retrying = false

    init(state: HeaderState, glyph: String, showsDemo: Bool, onRetry: @escaping () async -> Void) {
        self.state = state
        self.glyph = glyph
        self.showsDemo = showsDemo
        self.onRetry = onRetry
    }

    var body: some View {
        VStack(spacing: 18) {
            if showsDemo {
                HStack {
                    DemoChip()
                    Spacer(minLength: 0)
                }
            }

            VStack(spacing: 18) {
                StatusOrb(tone: state.tone, glyph: glyph, loading: state.loading)
                VStack(spacing: 8) {
                    Text(state.title)
                        .font(.largeTitle.weight(.bold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                    if let subtitle = state.subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkMuted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity)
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
        .padding(.top, showsDemo ? 4 : 28)
        .animation(Motion.out(0.3), value: state)
    }
}

/// A lit sphere in the state's colour with the state's shape inside. It settles with a small bounce when the state
/// changes (not with Reduce Motion), so a change is noticed without anything moving the rest of the time.
struct StatusOrb: View {
    private let tone: StatusTone
    private let glyph: String
    private let loading: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var scaled: CGFloat = 84
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    init(tone: StatusTone, glyph: String, loading: Bool) {
        self.tone = tone
        self.glyph = glyph
        self.loading = loading
    }

    var body: some View {
        let size = min(scaled, 120)

        ZStack {
            Circle()
                .fill(tone.fill.opacity(colorScheme == .dark ? 0.18 : 0.12))
                .frame(width: size * 1.45, height: size * 1.45)
            if loading {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [tone.fill.opacity(0.74), tone.fill],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay {
                        Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1)
                    }
                    .frame(width: size, height: size)
                    .shadow(color: tone.fill.opacity(0.42), radius: 18, x: 0, y: 10)
                ProgressView()
                    .controlSize(.large)
                    .tint(Color.white)
            } else {
                Image(decorative: glyph)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .id(glyph)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.88).combined(with: .opacity))
            }
        }
        .frame(width: size * 1.45, height: size * 1.45)
        .animation(Motion.inOut(0.5), value: tone)
        .animation(reduceMotion ? Motion.gentle : Motion.indicator, value: glyph)
        .accessibilityHidden(true)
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
