import AppKit
import TapwiseCore

/// The signature out on the Mac itself: a ring of green glass where you tap (Prefs.ripple, off at first).
/// Clicks go through it, and TouchSnap's own look at what is under the pointer doesn't see it.
final class TapRipple {
    static let shared = TapRipple()
    private static let side = 200.0, length = 0.6

    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.side, height: Self.side),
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
    private var hide: DispatchWorkItem?

    /// `p` counts from the top left, like the pointer in events.
    func show(_ kind: GestureKind, at p: CGPoint) {
        // Not for a drop: it would land in the picture a screenshot tool takes as you let go.
        guard kind != .drag, let root = panel.contentView?.layer, let main = NSScreen.screens.first else { return }
        let origin = NSPoint(x: p.x - Self.side / 2, y: main.frame.height - p.y - Self.side / 2)
        if hypot(origin.x - panel.frame.minX, origin.y - panel.frame.minY) > 1 { root.sublayers = nil }  // rings of a tap elsewhere
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        for dx in kind == .rightClick ? [-16.0, 16.0] : [0] { root.addSublayer(ring(dx)) }
        hide?.cancel()
        let w = DispatchWorkItem { [panel] in panel.orderOut(nil); root.sublayers = nil }
        hide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.length, execute: w)
    }

    /// A dark, a mint and a white line, so it shows on any background.
    private func ring(_ dx: Double) -> CALayer {
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let all = CALayer(), r = still ? 22.0 : 60
        all.frame = CGRect(x: dx, y: 0, width: Self.side, height: Self.side)
        for (hex, width, alpha, inset) in [(0x0F7D52, 9.0, 0.75, 0.0), (0xA5F3CB, 4.0, 0.9, 0.0), (0xFFFFFF, 1.2, 0.95, 2.0)] {
            let l = CAShapeLayer()
            l.frame = all.bounds
            l.path = CGPath(ellipseIn: all.bounds.insetBy(dx: Self.side / 2 - r + inset, dy: Self.side / 2 - r + inset), transform: nil)
            l.fillColor = nil
            l.strokeColor = Theme.rgb(hex).withAlphaComponent(alpha).cgColor
            l.lineWidth = width
            all.addSublayer(l)
        }
        all.opacity = 0  // once the animation ends
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = Self.length
        all.add(fade, forKey: "fade")
        if !still {
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.12
            grow.toValue = 1
            grow.duration = Self.length
            grow.timingFunction = CAMediaTimingFunction(controlPoints: 0.1, 0.8, 0.3, 1)
            all.add(grow, forKey: "grow")
        }
        return all
    }
}
