import SwiftUI

/// A small 24-hour dial for the backup schedule: 00 at the top, 06 on the right, 12 at the bottom, 18 on the left,
/// clockwise in Arabic too (a clock face never mirrors). Two thin rings carry the two times of day: a filled accent
/// dot on the outer ring for the last successful backup, a hollow gold ring on the inner ring for the next run. They
/// sit on different rings and differ in shape, so they stay apart at the same minute and read without colour.
/// A time that is missing gets no mark; the rows under the dial say so in words. The dial is a picture of those
/// rows: the screen names it once for VoiceOver without the times, which are read from their rows.
struct BackupClock: View {
    private let last: Date?
    private let next: Date?
    @ScaledMetric(relativeTo: .body) private var scaledSide: CGFloat = 200

    init(last: Date?, next: Date?) {
        self.last = last
        self.next = next
    }

    /// Where a moment sits on the dial: its local time of day as a share of a full turn (04:30 → 0.1875).
    /// Minutes come from the same calendar the app's written times use, so the mark and the words always agree.
    static func turn(for date: Date) -> Double {
        let parts = Fmt.calendar.dateComponents([.hour, .minute], from: date)
        return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) / 1440
    }

    var body: some View {
        let side = min(max(scaledSide, 180), 236)
        Canvas { context, size in
            let unit = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer = unit * 0.312
            let inner = unit * 0.25

            // Clockwise from the top, in screen coordinates (y grows downwards).
            func point(_ turn: Double, _ radius: CGFloat) -> CGPoint {
                let angle = turn * 2 * Double.pi
                return CGPoint(x: center.x + radius * CGFloat(sin(angle)), y: center.y - radius * CGFloat(cos(angle)))
            }
            func disc(_ at: CGPoint, _ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2))
            }

            // Hour marks: the four quarters are longer and carry their number.
            for hour in 0..<24 {
                let quarter = hour % 6 == 0
                let turn = Double(hour) / 24
                var tick = Path()
                tick.move(to: point(turn, unit * (quarter ? 0.350 : 0.358)))
                tick.addLine(to: point(turn, unit * (quarter ? 0.392 : 0.384)))
                context.stroke(
                    tick,
                    with: .color(Color.primary.opacity(quarter ? 0.5 : 0.24)),
                    style: StrokeStyle(lineWidth: quarter ? 1.5 : 1, lineCap: .round)
                )
                if quarter {
                    let label = Text(hour < 10 ? "0\(hour)" : "\(hour)")
                        .font(.system(size: unit * 0.055, weight: .medium).monospacedDigit())
                        .foregroundStyle(Palette.inkMuted)
                    // Hung off the end of its mark with a clear gap, so "06" never reads as "-06".
                    let anchor: UnitPoint = hour == 0 ? .bottom : hour == 6 ? .leading : hour == 12 ? .top : .trailing
                    context.draw(label, at: point(turn, unit * 0.418), anchor: anchor)
                }
            }

            context.stroke(disc(center, outer), with: .color(Color.accentColor.opacity(0.34)), lineWidth: 1.25)
            context.stroke(disc(center, inner), with: .color(Color.primary.opacity(0.16)), lineWidth: 1)

            // The moon: the copies run at night.
            let moon = unit * 0.13
            context.fill(disc(center, moon), with: .color(Palette.gold.opacity(0.17)))
            let full = disc(center, moon * 0.56)
            let bite = disc(CGPoint(x: center.x + moon * 0.25, y: center.y - moon * 0.2), moon * 0.47)
            context.fill(full.subtracting(bite), with: .color(Palette.gold))

            // Each mark sits on a patch of the panel's colour, so the ring's line stops short of it.
            let mark = unit * 0.024
            if let next {
                let at = point(Self.turn(for: next), inner)
                context.fill(disc(at, mark + 2.5), with: .color(Palette.surface))
                context.stroke(disc(at, mark - 0.5), with: .color(Palette.gold), lineWidth: 2)
            }
            if let last {
                let at = point(Self.turn(for: last), outer)
                context.fill(disc(at, mark + 2.5), with: .color(Palette.surface))
                context.fill(disc(at, mark), with: .color(Color.accentColor))
            }
        }
        .frame(width: side, height: side)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The dial's two marks as small swatches for the rows under it: same shapes, same colours.
struct BackupClockMark: View {
    enum Kind {
        /// Filled accent dot: the last successful backup.
        case last
        /// Hollow gold ring: the next run.
        case next
    }

    private let kind: Kind
    private let present: Bool
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 11

    /// - Parameter present: false when the time is missing and the dial carries no such mark (the swatch fades).
    init(_ kind: Kind, present: Bool = true) {
        self.kind = kind
        self.present = present
    }

    var body: some View {
        Group {
            switch kind {
            case .last:
                Circle().fill(Color.accentColor)
            case .next:
                Circle().strokeBorder(Palette.gold, lineWidth: 2)
            }
        }
        .frame(width: side, height: side)
        .opacity(present ? 1 : 0.35)
        .accessibilityHidden(true)
    }
}
