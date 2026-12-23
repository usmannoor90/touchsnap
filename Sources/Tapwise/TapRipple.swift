import AppKit
import TapwiseCore

/// The signature out on the Mac itself: glass that spreads where you tap (Prefs.ripple, off at first).
/// How it looks is the user's (RipplePage). Clicks go through it, and TouchSnap's own
/// look at what is under the pointer doesn't see it.
final class TapRipple {
    static let shared = TapRipple()
    /// One for each place still rippling, so a tap elsewhere lets the last ripple finish.
    private var spots: [RippleSpot] = []
    /// The color of the ripple being drawn; for Mixed, the next one with each tap.
    private var hue = RippleColor.green
    private var turn = -1

    /// For a choice just made: a moment later, once its menu has closed.
    func preview() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.spots.forEach { $0.clear() }  // the click's own ripple, in the old look
            self.playAtPointer()
        }
    }

    func playAtPointer() {
        guard let main = NSScreen.screens.first else { return }
        let p = NSEvent.mouseLocation
        show(.click, at: CGPoint(x: p.x, y: main.frame.height - p.y))
    }

    /// `p` counts from the top left, like the pointer in events.
    func show(_ kind: GestureKind, at p: CGPoint) {
        // Not for a drop: it would land in the picture a screenshot tool takes as you let go.
        guard kind != .drag, let main = NSScreen.screens.first else { return }
        hue = RippleColor(rawValue: Int(features.rippleColor)) ?? .green
        if hue == .mixed {
            turn = (turn + 1) % 7  // all but Frost
            hue = RippleColor.named[turn]
        }
        RippleGPU.prepare()
        spot(at: NSPoint(x: p.x, y: main.frame.height - p.y)).play(twoFingers: kind == .rightClick, colors: [0xA5F3CB, 0x1F9A68, 0x054A2D].map {
            Theme.rgb(hue.tint($0, own: Prefs.ownRippleColor))
        })
    }

    /// The one already there, else one at rest, else a new one; with four busy, the oldest.
    private func spot(at p: NSPoint) -> RippleSpot {
        let i = spots.firstIndex { $0.playing && hypot($0.center.x - p.x, $0.center.y - p.y) <= 1 }
            ?? spots.firstIndex { !$0.playing } ?? (spots.count < 4 ? nil : 0)
        let s = i.map { spots.remove(at: $0) } ?? RippleSpot()
        spots.append(s)
        if !s.playing || hypot(s.center.x - p.x, s.center.y - p.y) > 1 { s.move(to: p) }
        return s
    }
}

/// A clear window around one tap, and the ripples in it.
private final class RippleSpot {
    private static let side = 340.0  // room for two of the largest, side by side
    private(set) var center = NSPoint.zero
    private(set) var playing = false
    private var hide: DispatchWorkItem?
    private let gpu = RippleGPU()
    private let panel: NSPanel = {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: side, height: side),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.moveToActiveSpace, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.contentView?.wantsLayer = true
        return p
    }()

    func move(to p: NSPoint) {
        clear()
        center = p
        panel.setFrameOrigin(NSPoint(x: p.x - Self.side / 2, y: p.y - Self.side / 2))
    }

    /// `colors`: light, middle, dark.
    func play(twoFingers: Bool, colors: [NSColor]) {
        guard let view = panel.contentView, let root = view.layer else { return }
        playing = true
        panel.orderFrontRegardless()
        // A little longer than the choice says: the end is so faint that it would seem shorter.
        let r = features.rippleSize, time = features.rippleTime * 1.3, apart = r * 0.28
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        // Two fingers never land at exactly the same moment.
        for (dx, after) in twoFingers ? [(-apart, 0), (apart, 0.035)] : [(0, 0)] {
            if !still, gpu.add(in: view, at: Self.side / 2 + dx, radius: r, time: time, after: after, colors: colors.map(floats)) { continue }
            root.addSublayer(ring(r * 0.4, dx, time, colors))
        }
        hide?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.clear() }
        hide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + time + 0.05, execute: w)
    }

    func clear() {
        hide?.cancel()
        playing = false
        gpu.clear()
        panel.contentView?.layer?.sublayers = nil
        panel.orderOut(nil)
    }

    private func floats(_ c: NSColor) -> SIMD4<Float> {
        SIMD4(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent), 1)
    }

    /// Reduce Motion, or no graphics chip: a ring that stays in place and fades, with a dark edge so it shows on white too.
    private func ring(_ r: Double, _ dx: Double, _ time: Double, _ colors: [NSColor]) -> CALayer {
        let all = CALayer(), width = (3 + r * 0.12) * features.rippleWidth
        all.frame = CGRect(x: dx, y: 0, width: Self.side, height: Self.side)
        for (line, color) in [(width + 3, colors[2].withAlphaComponent(0.5)), (width, colors[0])] {
            let l = CAShapeLayer()
            l.path = CGPath(ellipseIn: CGRect(x: Self.side / 2 - r, y: Self.side / 2 - r, width: 2 * r, height: 2 * r), transform: nil)
            l.fillColor = nil
            l.strokeColor = color.cgColor
            l.lineWidth = line
            all.addSublayer(l)
        }
        all.opacity = 0  // stays gone after the fade
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [features.rippleStrength, features.rippleStrength, 0]
        fade.keyTimes = [0, 0.2, 1]
        fade.duration = time
        all.add(fade, forKey: nil)
        return all
    }
}
