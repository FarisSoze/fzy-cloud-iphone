import SwiftUI

/// The last 24 hours as one clock face: day and night on the ring, every event as a dot, the nightly backup as the
/// moon, the next one as a hollow ring, and the hand at "now". Drawn like any clock (midnight at the top, clockwise)
/// in every layout direction. Hidden from VoiceOver: the panel around it says the same in words.
struct NightDial: View {
    let now: Date
    let events: [CloudEvent]
    let lastBackup: Date?
    let nextBackup: Date?
    let running: Bool
    /// False while the PC is not answering: the marks turn grey, nothing reads as live.
    let live: Bool

    init(
        now: Date,
        events: [CloudEvent] = [],
        lastBackup: Date? = nil,
        nextBackup: Date? = nil,
        running: Bool = false,
        live: Bool = true
    ) {
        self.now = now
        self.events = events
        self.lastBackup = lastBackup
        self.nextBackup = nextBackup
        self.running = running
        self.live = live
    }

    var body: some View {
        Canvas { context, size in
            render(&context, size: size)
        }
        .aspectRatio(1, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    // MARK: Geometry

    /// Where a time falls in its day: 0 at midnight, 0.5 at noon.
    private static func dayFraction(_ date: Date) -> Double {
        let parts = Fmt.calendar.dateComponents([.hour, .minute, .second], from: date)
        let seconds = (parts.hour ?? 0) * 3600 + (parts.minute ?? 0) * 60 + (parts.second ?? 0)
        return Double(seconds) / 86_400
    }

    /// A point on a circle for a fraction of the day: midnight at the top, running clockwise on screen.
    private static func point(_ fraction: Double, radius: CGFloat, center: CGPoint) -> CGPoint {
        let angle = (fraction - 0.25) * 2 * Double.pi
        return CGPoint(
            x: center.x + radius * CGFloat(cos(angle)),
            y: center.y + radius * CGFloat(sin(angle))
        )
    }

    /// A clockwise arc between two times of day (wraps past midnight), as short straight steps.
    private static func arc(from start: Double, to end: Double, radius: CGFloat, center: CGPoint) -> Path {
        var span = end - start
        while span <= 0 { span += 1 }
        let steps = max(2, Int((span * 360).rounded(.up)))
        var path = Path()
        for step in 0...steps {
            let fraction = start + span * Double(step) / Double(steps)
            let spot = point(fraction, radius: radius, center: center)
            if step == 0 {
                path.move(to: spot)
            } else {
                path.addLine(to: spot)
            }
        }
        return path
    }

    private static func disc(at spot: CGPoint, diameter: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: spot.x - diameter / 2, y: spot.y - diameter / 2, width: diameter, height: diameter))
    }

    /// Distance between two times of day around the clock, 0 to 0.5.
    private static func gap(_ a: Double, _ b: Double) -> Double {
        let raw = abs(a - b)
        return min(raw, 1 - raw)
    }

    // MARK: Drawing

    private func render(_ context: inout GraphicsContext, size: CGSize) {
        let side = min(size.width, size.height)
        guard side > 40 else { return }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let band: CGFloat = 8
        let ring = side / 2 - 12
        let nowFraction = Self.dayFraction(now)
        let windowStart = now.addingTimeInterval(-86_400)

        // Day (6 to 18) a little lighter than the night on the ring.
        context.stroke(
            Self.arc(from: 0.25, to: 0.75, radius: ring, center: center),
            with: .color(Color.white.opacity(0.14)),
            style: StrokeStyle(lineWidth: band, lineCap: .butt)
        )
        context.stroke(
            Self.arc(from: 0.75, to: 0.25, radius: ring, center: center),
            with: .color(Color.white.opacity(0.06)),
            style: StrokeStyle(lineWidth: band, lineCap: .butt)
        )

        // Hours: a tick each, longer every six.
        for hour in 0..<24 {
            let major = hour % 6 == 0
            let fraction = Double(hour) / 24
            var tick = Path()
            tick.move(to: Self.point(fraction, radius: ring - band / 2 - 5, center: center))
            tick.addLine(to: Self.point(fraction, radius: ring - band / 2 - (major ? 13 : 8), center: center))
            context.stroke(
                tick,
                with: .color(Color.white.opacity(major ? 0.5 : 0.2)),
                style: StrokeStyle(lineWidth: major ? 1.5 : 1, lineCap: .round)
            )
        }

        let labels: [(Double, String)] = [(0, "12 ص"), (0.25, "6 ص"), (0.5, "12 م"), (0.75, "6 م")]
        for (fraction, text) in labels {
            var label = context.resolve(
                Text(verbatim: text).font(.system(size: 10, weight: .medium).monospacedDigit())
            )
            label.shading = .color(Night.label)
            context.draw(label, at: Self.point(fraction, radius: ring - band / 2 - 26, center: center), anchor: .center)
        }

        // A backup running now: the last stretch of the ring before the hand, in the hand's blue.
        if running {
            context.stroke(
                Self.arc(from: nowFraction - 0.04, to: nowFraction, radius: ring, center: center),
                with: .color(live ? Night.hand.opacity(0.9) : Color.white.opacity(0.35)),
                style: StrokeStyle(lineWidth: band, lineCap: .round)
            )
        }

        // Events of the last 24 hours. Problems last, so they sit on top.
        let recent = events
            .filter { event in
                guard let time = event.time else { return false }
                return time > windowStart && time <= now
            }
            .sorted { !$0.kind.isAlert && $1.kind.isAlert }
        for event in recent {
            guard let time = event.time else { continue }
            let spot = Self.point(Self.dayFraction(time), radius: ring, center: center)
            let diameter: CGFloat = event.kind.isAlert ? 8 : 6
            context.fill(Self.disc(at: spot, diameter: diameter + 4), with: .color(Night.middle))
            context.fill(
                Self.disc(at: spot, diameter: diameter),
                with: .color(live ? event.kind.nightColor : Color.white.opacity(0.4))
            )
        }

        // The next nightly backup: a hollow ring, unless it sits right on top of the last one.
        let lastFraction: Double? = {
            guard let last = lastBackup, last > windowStart, last <= now, !running else { return nil }
            return Self.dayFraction(last)
        }()
        if let next = nextBackup, next > now, next.timeIntervalSince(now) < 86_400 {
            let fraction = Self.dayFraction(next)
            let overlaps = lastFraction.map { Self.gap($0, fraction) < 0.03 } ?? false
            if !overlaps {
                let spot = Self.point(fraction, radius: ring, center: center)
                context.fill(Self.disc(at: spot, diameter: 14), with: .color(Night.middle))
                context.stroke(
                    Self.disc(at: spot, diameter: 9),
                    with: .color(live ? Night.moon.opacity(0.85) : Color.white.opacity(0.4)),
                    lineWidth: 1.5
                )
            }
        }

        // The last nightly backup: the moon, on its hour.
        if let lastFraction {
            let spot = Self.point(lastFraction, radius: ring, center: center)
            context.fill(Self.disc(at: spot, diameter: 24), with: .color(Night.middle))
            var moon = context.resolve(Image("Icon/NightPending").renderingMode(.template))
            moon.shading = .color(live ? Night.moon : Color.white.opacity(0.5))
            context.draw(moon, at: spot, anchor: .center)
        }

        // The hand at "now".
        let handColor = live ? Night.hand : Color.white.opacity(0.4)
        var hand = Path()
        hand.move(to: center)
        hand.addLine(to: Self.point(nowFraction, radius: ring - band / 2 - 16, center: center))
        context.stroke(hand, with: .color(handColor), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        if running {
            let spot = Self.point(nowFraction, radius: ring, center: center)
            context.fill(Self.disc(at: spot, diameter: 24), with: .color(Night.middle))
            var moon = context.resolve(Image("Icon/NightPending").renderingMode(.template))
            moon.shading = .color(live ? Night.moon : Color.white.opacity(0.5))
            context.draw(moon, at: spot, anchor: .center)
        } else {
            let tip = Self.point(nowFraction, radius: ring, center: center)
            context.fill(Self.disc(at: tip, diameter: 14), with: .color(Night.middle))
            context.fill(Self.disc(at: tip, diameter: 9), with: .color(handColor))
        }
        context.fill(Self.disc(at: center, diameter: 10), with: .color(handColor))
        context.fill(Self.disc(at: center, diameter: 4), with: .color(Night.middle))
    }
}
