import SwiftUI
import TapwiseCore

/// A short looping picture: what your hand does on the left, what the Mac does on the right.
/// Plays twice when its page opens, then rests on the result; pointing at it plays it again.
/// Reduce Motion: only the result.
struct DemoCanvas: View {
    let cycle: Double
    let result: Double  // the moment that shows the outcome
    let caption: String
    var desktop = false  // drawn on the whole desktop, not beside a trackpad
    let draw: (Double, GraphicsContext, CGSize) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var started = Box<Date?>(nil)

    var body: some View {
        VStack(spacing: 6) {
            Group {
                if let start = started.value, !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1 / 60)) { ctx in
                        let t = max(ctx.date.timeIntervalSince(start), 0)
                        let now = t < cycle * 2 ? t.truncatingRemainder(dividingBy: cycle) : result
                        Canvas { g, size in draw(now, g, size) }
                    }
                } else {
                    Canvas { g, size in draw(result, g, size) }
                }
            }
            .frame(maxWidth: .infinity).frame(height: 132)
            .background { if desktop { Wallpaper() } else { Theme.stage } }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(caption).font(.callout).foregroundStyle(Theme.quiet)
        }
        .onAppear(perform: play)
        .onHover { if $0 { play() } }
    }

    private func play() {
        guard started.value == nil else { return }
        started.value = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + cycle * 2) { started.value = nil }
    }
}

/// 0 before `from`, 1 after `to`, easing in between.
private func ramp(_ t: Double, _ from: Double, _ to: Double) -> Double {
    let p = min(max((t - from) / (to - from), 0), 1)
    return p * p * (3 - 2 * p)
}

/// The drawing pieces every demo shares.
private extension GraphicsContext {
    /// The trackpad on the left and the Mac's screen on the right.
    func stage(_ size: CGSize) -> (pad: CGRect, screen: CGRect) {
        let inner = CGRect(origin: .zero, size: size).insetBy(dx: 12, dy: 14)
        let w = min(inner.width, 300), x = inner.midX - w / 2
        let pad = CGRect(x: x, y: inner.minY, width: w * 0.42, height: inner.height)
        let screen = CGRect(x: x + w * 0.48, y: inner.minY, width: w * 0.52, height: inner.height)
        lifted.fill(Path(roundedRect: pad, cornerRadius: 11), with: .linearGradient(Gradient(colors: Theme.silver), startPoint: pad.origin, endPoint: CGPoint(x: pad.maxX, y: pad.maxY)))
        fill(Path(roundedRect: screen, cornerRadius: 11), with: .color(.black))
        let glass = screen.insetBy(dx: 4, dy: 4)
        var inside = self
        inside.clip(to: Path(roundedRect: glass, cornerRadius: 7))
        Wallpaper.draw(inside, in: glass)
        return (pad, screen)
    }

    /// What is drawn with this throws a soft shadow.
    var lifted: GraphicsContext {
        var g = self
        g.addFilter(.shadow(color: .black.opacity(0.28), radius: 5, y: 3))
        return g
    }

    /// A small white Finder window.
    func window(_ r: CGRect, _ title: String) {
        lifted.fill(Path(roundedRect: r, cornerRadius: 10), with: .color(.white))
        draw(Text(title).font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.text), at: CGPoint(x: r.midX, y: r.minY + 13))
    }

    func symbol(_ name: String, _ size: Double, _ color: Color, at p: CGPoint, opacity: Double = 1) {
        guard opacity > 0 else { return }
        draw(Text(Image(systemName: name)).font(.system(size: size)).foregroundColor(color.opacity(opacity)), at: p)
    }

    /// `p` is the arrow's tip.
    func cursor(at p: CGPoint) {
        let arrow = Path { a in
            a.addLines([(0, 0), (0, 14.5), (3.4, 11.4), (5.5, 16.2), (7.9, 15.1), (5.8, 10.5), (10.4, 10.5)].map { CGPoint(x: p.x + $0.0, y: p.y + $0.1) })
            a.closeSubpath()
        }
        lifted.stroke(arrow, with: .color(.white), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
        fill(arrow, with: .color(.black))
    }

    func rings(at c: CGPoint, since: Double, color: Color) {
        guard since >= 0, since < 0.5 else { return }
        let p = since / 0.5, r = 9 + 17 * p
        stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
               with: .color(color.opacity(1 - p)), lineWidth: 2)
    }
}

/// One trackpad gesture and what it does.
struct GestureDemo: View {
    enum Kind { case tap, doubleTap, tapDrag, safeMove, rightClick }
    let kind: Kind

    private struct Touch { let start, end: Double; var slides = false }
    private var touches: [Touch] {
        switch kind {
        case .tap, .rightClick: return [Touch(start: 0.7, end: 0.85)]
        case .doubleTap: return [Touch(start: 0.6, end: 0.72), Touch(start: 0.88, end: 1.0)]
        case .tapDrag: return [Touch(start: 0.5, end: 0.62), Touch(start: 0.74, end: 2.3, slides: true)]
        case .safeMove: return [Touch(start: 0.5, end: 0.62), Touch(start: 1.2, end: 2.5, slides: true)]
        }
    }
    private var timing: (cycle: Double, result: Double, caption: String) {
        switch kind {
        case .tap: return (2.6, 1.6, "Tap \u{2192} click")
        case .doubleTap: return (3.0, 1.9, "Tap, tap \u{2192} opens")
        case .tapDrag: return (3.8, 3.0, "Tap, touch again, slide \u{2192} moves it")
        case .safeMove: return (3.8, 3.0, "Tap, pause, slide \u{2192} stays put")
        case .rightClick: return (2.8, 1.7, "Two-finger tap \u{2192} menu")
        }
    }

    var body: some View {
        DemoCanvas(cycle: timing.cycle, result: timing.result, caption: timing.caption, draw: draw)
    }

    private func draw(_ t: Double, _ g: GraphicsContext, _ size: CGSize) {
        let (pad, screen) = g.stage(size)
        let slide = touches.last.map { $0.slides ? ramp(t, $0.start + 0.15, $0.end - 0.15) : 0 } ?? 0
        let end = touches.last!.end

        // The hand: a ghost shows where the finger goes, so the pad is never empty.
        let finger = CGPoint(x: pad.minX + pad.width * (timing.cycle > 3.5 ? 0.25 + 0.5 * slide : 0.5), y: pad.midY)
        for dx in kind == .rightClick ? [-13.0, 13.0] : [0.0] {
            let c = CGPoint(x: finger.x + dx, y: finger.y)
            let down = touches.map { ramp(t, $0.start - 0.06, $0.start) - ramp(t, $0.end, $0.end + 0.06) }.max()!
            let r = 11 - 2 * down
            let dot = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            g.fill(dot, with: .color(Theme.finger.opacity(0.1 + 0.75 * down)))
            g.stroke(dot, with: .color(Theme.finger.opacity(0.35 * (1 - down))), lineWidth: 1.5)
            for touch in touches where !touch.slides { g.rings(at: c, since: t - touch.end, color: Theme.green) }
        }

        // The Mac.
        let left = CGPoint(x: screen.minX + screen.width * 0.27, y: screen.midY)
        let travel = screen.width * 0.46 * slide
        switch kind {
        case .tap:
            let on = ramp(t, end, end + 0.12)
            let c = CGPoint(x: screen.midX, y: screen.midY)
            let button = CGRect(x: c.x - 32, y: c.y - 13, width: 64, height: 26)
            g.lifted.fill(Path(roundedRect: button, cornerRadius: 13), with: .color(.white))
            g.fill(Path(roundedRect: button, cornerRadius: 13), with: .color(Color(nsColor: Theme.rgb(0x0B7148)).opacity(on)))
            g.symbol("checkmark", 13, .white, at: c, opacity: on)
            g.cursor(at: CGPoint(x: c.x + 20, y: c.y + 6))
        case .doubleTap:
            let open = ramp(t, end, end + 0.25)
            let c = CGPoint(x: screen.midX, y: screen.midY)
            g.lifted.symbol("folder.fill", 36, .white, at: c, opacity: 1 - open)
            if open > 0 {
                let w = screen.width * (0.4 + 0.42 * open), h = screen.height * (0.4 + 0.36 * open)
                let window = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
                g.lifted.fill(Path(roundedRect: window, cornerRadius: 7), with: .color(.white.opacity(open)))
                for i in -1...1 { g.symbol("doc.fill", 18, Theme.file, at: CGPoint(x: c.x + Double(i) * w * 0.28, y: c.y), opacity: open) }
            }
            g.cursor(at: CGPoint(x: c.x + 8, y: c.y + 8))
        case .tapDrag, .safeMove:
            let carried = kind == .tapDrag
            let held = carried ? ramp(t, 0.74, 0.86) - ramp(t, end, end + 0.08) : 0
            let home = left, to = CGPoint(x: left.x + travel, y: left.y)
            if carried { g.symbol("doc.fill", 30, .white, at: home, opacity: 0.3) }
            g.lifted.symbol("doc.fill", 30 + 4 * held, .white, at: carried ? to : home)
            g.cursor(at: CGPoint(x: to.x + 4, y: to.y + 6))
        case .rightClick:
            let open = ramp(t, end, end + 0.14)
            let tip = CGPoint(x: screen.minX + screen.width * 0.26, y: screen.minY + screen.height * 0.2)
            if open > 0 {
                let menu = CGRect(x: tip.x + 4, y: tip.y + 4, width: screen.width * 0.56, height: screen.height * 0.66)
                g.lifted.fill(Path(roundedRect: menu, cornerRadius: 7), with: .color(.white.opacity(open)))
                for i in 0..<4 {
                    let row = CGRect(x: menu.minX + 8, y: menu.minY + 9 + Double(i) * (menu.height - 14) / 4, width: menu.width * [0.6, 0.75, 0.5, 0.65][i], height: 5)
                    g.fill(Path(roundedRect: row, cornerRadius: 2.5), with: .color((i == 0 ? Theme.file : Theme.text.opacity(0.22)).opacity(open)))
                }
            }
            g.cursor(at: tip)
        }
    }
}

/// The shelf: a file goes up to it from one folder, waits, and comes out in another.
struct ShelfDemo: View {
    let place: ShelfPlace

    var body: some View {
        DemoCanvas(cycle: 5, result: 2.3, caption: "Drop it on the shelf \u{2192} drag it out where you need it", desktop: true) { t, g, size in
            let w = min(size.width - 24, 440), x0 = (size.width - w) / 2, side = w * 0.32
            let x1 = place == .side ? x0 + side + 20 : x0 + w - side  // room for the side bar
            let up = ramp(t, 0.6, 1.5), down = ramp(t, 3, 3.9), held = up * (1 - down)
            for (x, title) in [(x0, "Downloads"), (x1, "Projects")] {
                let r = CGRect(x: x, y: 30, width: side, height: size.height - 44)
                g.window(r, title)
            }
            // The shelf sits where the user wants it, and opens for as long as a file is on its way or on it.
            let open = ramp(t, 0.6, 0.85) - ramp(t, 3.9, 4.2)
            let wide = CGFloat(open)  // Xcode 26.3 can't tell the number types apart in these sums
            let shelf: CGRect
            switch place {
            case .notch: shelf = CGRect(x: size.width / 2 - 34 - 14 * wide, y: -12, width: 68 + 28 * wide, height: 24 + 42 * wide)
            case .side: shelf = CGRect(x: size.width - 70 * wide, y: size.height / 2 - 34, width: 82, height: 68)
            case .floating: shelf = CGRect(x: size.width / 2 - 48, y: size.height - 66 * wide, width: 96, height: 54)
            }
            let inner = place == .notch ? CGRect(x: shelf.minX + 8, y: 17, width: shelf.width - 16, height: 30)
                : CGRect(x: shelf.minX + 8, y: shelf.minY + 8, width: place == .side ? 54 : shelf.width - 16, height: shelf.height - 16)
            // Dark glass, like the real one: what is behind shows through, with a thin light in the edge.
            g.fill(Path(roundedRect: shelf, cornerRadius: 12), with: .color(.black.opacity(0.62)))
            g.stroke(Path(roundedRect: shelf.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 11.5), with: .color(.white.opacity(0.45 * open)), lineWidth: 1)
            if place == .notch { g.fill(Path(roundedRect: CGRect(x: size.width / 2 - 34, y: -12, width: 68, height: 24), cornerRadius: 6), with: .color(.black)) }
            g.stroke(Path(roundedRect: inner, cornerRadius: 8),
                     with: .color(Theme.mint.opacity(open * (1 - held))), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            let from = CGPoint(x: x0 + side / 2, y: size.height * 0.62), top = place == .side ? CGPoint(x: size.width - 35, y: size.height / 2) : CGPoint(x: size.width / 2, y: place == .notch ? 32 : size.height - 39)
            let to = CGPoint(x: x1 + side / 2, y: from.y)
            let p = CGPoint(x: from.x + (top.x - from.x) * up + (to.x - top.x) * down, y: from.y + (top.y - from.y) * up + (to.y - top.y) * down)
            g.symbol("doc.fill", 28, Theme.file, at: p)
            if t < 1.9 || t > 2.7 { g.cursor(at: CGPoint(x: p.x + 5, y: p.y + 7)) }
        }
    }
}

/// Finder keys: the key that is pressed, and what Finder does.
struct FinderKeysDemo: View {
    enum Kind { case openBack, cutPaste }
    var kind = Kind.openBack

    var body: some View {
        if kind == .openBack {
            DemoCanvas(cycle: 4.2, result: 1.8, caption: "Return opens \u{00B7} Delete goes back", desktop: true, draw: draw)
        } else {
            DemoCanvas(cycle: 4.4, result: 3.4, caption: "\u{2318}X cuts \u{00B7} \u{2318}V moves it here", desktop: true, draw: draw)
        }
    }

    private func draw(_ t: Double, _ g: GraphicsContext, _ size: CGSize) {
        let w = min(size.width - 24, 440), x0 = (size.width - w) / 2
        let first = 0.8, second = 2.5
        let names = kind == .openBack ? ["\u{23CE} Return", "\u{232B} Delete"] : ["\u{2318}X", "\u{2318}V"]
        for (i, name) in names.enumerated() {
            let at = i == 0 ? first : second
            let down = ramp(t, at - 0.08, at) - ramp(t, at + 0.22, at + 0.34)
            let key = CGRect(x: x0, y: 18 + Double(i) * 48 + 2 * down, width: w * 0.27, height: 36)
            g.fill(Path(roundedRect: key.offsetBy(dx: 0, dy: 3 - 2 * down), cornerRadius: 8), with: .color(Color(nsColor: Theme.rgb(0xB9C2CA))))
            g.fill(Path(roundedRect: key, cornerRadius: 8), with: .color(.white))
            g.fill(Path(roundedRect: key, cornerRadius: 8), with: .color(Theme.mint.opacity(down)))
            g.draw(Text(name).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundColor(Theme.text), at: CGPoint(x: key.midX, y: key.midY))
        }
        let area = CGRect(x: x0 + w * 0.33, y: 14, width: w * 0.67, height: size.height - 28)
        if kind == .openBack {
            let inside = ramp(t, first, first + 0.25) - ramp(t, second, second + 0.25)
            g.window(area, inside > 0.5 ? "Desktop \u{203A} Projects" : "Desktop")
            let y = area.midY + 9
            g.symbol("folder.fill", 32 + 16 * inside, Theme.folder, at: CGPoint(x: area.midX, y: y), opacity: 1 - inside)
            for i in -1...1 { g.symbol("doc.fill", 26, Theme.file, at: CGPoint(x: area.midX + Double(i) * 48, y: y), opacity: inside) }
        } else {
            let half = (area.width - 10) / 2
            let a = CGRect(x: area.minX, y: area.minY, width: half, height: area.height), b = a.offsetBy(dx: half + 10, dy: 0)
            g.window(a, "Desktop"); g.window(b, "Photos")
            let cut = ramp(t, first, first + 0.15), go = ramp(t, second, second + 0.4)
            let p = CGPoint(x: a.midX + (b.midX - a.midX) * go, y: a.midY + 9)
            g.symbol("photo.fill", 28, Theme.file, at: p, opacity: 1 - 0.5 * cut * (1 - go))
            let badge = cut * (1 - go)
            if badge > 0 {
                let c = CGPoint(x: p.x + 17, y: p.y - 13)
                g.fill(Path(ellipseIn: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)), with: .color(Theme.pending.opacity(badge)))
                g.symbol("scissors", 10, Theme.ink, at: c, opacity: badge)
            }
        }
    }
}
