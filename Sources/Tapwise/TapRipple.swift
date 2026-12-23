import AppKit
import TapwiseCore

/// The signature out on the Mac itself: glass that spreads where you tap (Prefs.ripple, off at first).
/// How it looks is the user's (RipplePage). Clicks go through it, and TouchSnap's own
/// look at what is under the pointer doesn't see it.
final class TapRipple {
    static let shared = TapRipple()
    private static let side = 340.0  // room for two of the largest, side by side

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
    /// The color of the ripple being drawn; for Mixed, the next one with each tap.
    private var hue = RippleColor.green
    private var turn = -1
    private let gpu = RippleGPU()

    /// For a choice just made: a moment later, once its menu has closed.
    func preview() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.clear()  // the click's own ripple, in the old look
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
        guard kind != .drag, let root = panel.contentView?.layer, let main = NSScreen.screens.first else { return }
        let origin = NSPoint(x: p.x - Self.side / 2, y: main.frame.height - p.y - Self.side / 2)
        if hypot(origin.x - panel.frame.minX, origin.y - panel.frame.minY) > 1 { clear() }  // ripples of a tap elsewhere
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        hue = RippleColor(rawValue: Int(features.rippleColor)) ?? .green
        if hue == .mixed {
            turn = (turn + 1) % 7  // all but Frost
            hue = RippleColor.named[turn]
        }
        let r = features.rippleSize, apart = kind == .rightClick ? r * 0.28 : 0
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        RippleGPU.prepare()
        for dx in apart > 0 ? [-apart, apart] : [0] {
            if !still, RippleGPU.styles.contains(features.rippleStyle), let view = panel.contentView,
               gpu.add(in: view, at: Self.side / 2 + dx, radius: r, colors: [0xA5F3CB, 0x1F9A68, 0x054A2D].map(floats)) { continue }
            root.addSublayer(ripple(r, dx, still: still))
        }
        hide?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil); self?.clear() }
        hide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + features.rippleTime, execute: w)
    }

    private func clear() {
        gpu.clear()
        panel.contentView?.layer?.sublayers = nil
    }

    private func floats(_ green: Int) -> SIMD4<Float> {
        let c = color(green).components ?? [0, 0, 0, 1]
        return SIMD4(Float(c[0]), Float(c[1]), Float(c[2]), 1)
    }

    private func ripple(_ r: Double, _ dx: Double, still: Bool) -> CALayer {
        let all = layer(), time = features.rippleTime
        all.frame.origin.x = dx
        all.opacity = Float(features.rippleStrength)
        if still {
            let one = ring(r * 0.4)
            all.addSublayer(one)
            fade(one, time, hold: 0.2)
            return all
        }
        switch features.rippleStyle {
        case 4:  // a drop: a lens that swells, shines and is gone
            let drop = lens(r * 0.8)
            all.addSublayer(drop)
            grow(drop, time)
            fade(drop, time, hold: 0.35)
        case 5:  // a spark: short strokes flying out of a small ring
            let small = ring(r * 0.45), rays = sparks(r, time)
            all.addSublayer(small)
            all.addSublayer(rays)
            grow(small, time)
            fade(small, time, hold: 0.1)
            fade(rays, time, hold: 0.3)
        case 6:  // bubbles: small drops floating up and out
            let some = bubbles(r, time)
            all.addSublayer(some)
            fade(some, time, hold: 0.45)
        case 7:  // a glow: no lines, only light
            let light = glow(r)
            all.addSublayer(light)
            grow(light, time)
            fade(light, time, hold: 0.1)
        default:  // rings: one wave, and a fainter one after it
            let flash = lens(r * 0.5), first = ring(r), second = ring(r * 0.62)
            for l in [flash, second, first] { all.addSublayer(l) }
            grow(flash, time * 0.7)
            fade(flash, time * 0.7, hold: 0)
            grow(first, time)
            fade(first, time, hold: 0.15)
            grow(second, time * 0.85, after: time * 0.15)
            fade(second, time * 0.85, hold: 0.1, after: time * 0.15)
        }
        return all
    }

    // MARK: Shapes, drawn full size

    private func layer() -> CALayer {
        let l = CALayer()
        l.frame = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
        return l
    }

    private func color(_ green: Int, _ alpha: Double = 1) -> CGColor {
        Theme.rgb(hue.tint(green, own: Prefs.ownRippleColor)).withAlphaComponent(alpha).cgColor
    }

    private func circle(_ r: Double) -> CGPath {
        CGPath(ellipseIn: CGRect(x: Self.side / 2 - r, y: Self.side / 2 - r, width: 2 * r, height: 2 * r), transform: nil)
    }

    private func line(_ path: CGPath, _ width: Double, _ color: CGColor) -> CAShapeLayer {
        let l = CAShapeLayer()
        l.frame = layer().frame
        l.path = path
        l.fillColor = nil
        l.strokeColor = color
        l.lineWidth = width
        l.lineCap = .round
        return l
    }

    /// A band of glass: lit from the top left, with a dark edge so it shows on white too.
    private func ring(_ r: Double) -> CALayer {
        let all = layer(), width = (3 + r * 0.05) * features.rippleWidth
        all.addSublayer(line(circle(r), width + 3, color(0x054A2D, 0.5)))
        let band = CAGradientLayer()
        band.frame = all.bounds
        band.colors = [NSColor.white.cgColor, color(0xA5F3CB), color(0x1F9A68), color(0x4FD39A)]
        band.locations = [0.3, 0.42, 0.62, 0.72]
        band.startPoint = CGPoint(x: 0.1, y: 0.9)
        band.endPoint = CGPoint(x: 0.9, y: 0.1)
        band.mask = line(circle(r), width, .black)
        all.addSublayer(band)
        return all
    }

    /// A drop of glass: clear in the middle, deeper at its rim, with a shine.
    private func lens(_ r: Double) -> CALayer {
        let all = layer()
        let body = CAGradientLayer()
        body.type = .radial
        body.frame = CGRect(x: Self.side / 2 - r, y: Self.side / 2 - r, width: 2 * r, height: 2 * r)
        body.cornerRadius = r
        body.masksToBounds = true
        body.startPoint = CGPoint(x: 0.5, y: 0.5)
        body.endPoint = CGPoint(x: 1, y: 1)
        body.colors = [color(0xA5F3CB, 0.1), color(0x4FD39A, 0.28), color(0x0B7148, 0.7)]
        body.locations = [0, 0.45, 0.72]
        all.addSublayer(body)
        all.addSublayer(line(circle(r - 1), 1.5 * features.rippleWidth, color(0xA5F3CB, 0.9)))
        let shine = CGMutablePath()
        shine.addArc(center: CGPoint(x: Self.side / 2, y: Self.side / 2), radius: r * 0.76, startAngle: .pi * 0.6, endAngle: .pi * 0.88, clockwise: false)
        all.addSublayer(line(shine, r * 0.09, NSColor.white.withAlphaComponent(0.9).cgColor))
        return all
    }

    private func sparks(_ r: Double, _ time: Double) -> CALayer {
        let all = CAReplicatorLayer(), n = 10, long = r * 0.24
        all.frame = layer().frame
        all.instanceCount = n
        all.instanceTransform = CATransform3DMakeRotation(2 * .pi / Double(n), 0, 0, 1)
        let ray = CALayer()
        ray.bounds = CGRect(x: 0, y: 0, width: (3 + r * 0.03) * features.rippleWidth, height: long)
        ray.position = CGPoint(x: Self.side / 2, y: Self.side / 2 + r)
        ray.cornerRadius = ray.bounds.width / 2
        ray.backgroundColor = color(0x4FD39A)
        ray.borderColor = color(0x054A2D, 0.55)
        ray.borderWidth = 1
        all.addSublayer(ray)
        let fly = CABasicAnimation(keyPath: "position.y")
        fly.fromValue = Self.side / 2 + r * 0.25
        let thin = CABasicAnimation(keyPath: "transform.scale.y")
        thin.toValue = 0.3
        for a in [fly, thin] {
            a.duration = time
            a.timingFunction = Self.out
            ray.add(a, forKey: a.keyPath)
        }
        return all
    }

    private func bubbles(_ r: Double, _ time: Double) -> CALayer {
        let all = layer(), n = 9
        for i in 0..<n {
            // Spread evenly around, but never the same twice in distance and size.
            let angle = (Double(i) + .random(in: -0.3...0.3)) * 2 * .pi / Double(n), far = r * .random(in: 0.55...1)
            let b = lens(r * .random(in: 0.09...0.17) * features.rippleWidth.squareRoot())
            all.addSublayer(b)
            let drift = CABasicAnimation(keyPath: "transform.translation")
            drift.toValue = NSValue(size: NSSize(width: cos(angle) * far, height: sin(angle) * far + r * 0.18))
            drift.duration = time
            drift.timingFunction = Self.out
            drift.fillMode = .forwards
            drift.isRemovedOnCompletion = false
            b.add(drift, forKey: nil)
        }
        return all
    }

    private func glow(_ r: Double) -> CALayer {
        let all = CAGradientLayer()
        all.type = .radial
        all.frame = layer().frame
        all.startPoint = CGPoint(x: 0.5, y: 0.5)
        all.endPoint = CGPoint(x: 1, y: 1)
        let edge = r / (Self.side / 2)
        all.colors = [color(0xA5F3CB, 0.95), color(0x4FD39A, 0.7), color(0x1F9A68, 0.35), color(0x1F9A68, 0)]
        all.locations = [0, 0.3, 0.65, 1].map { NSNumber(value: $0 * edge) }
        return all
    }

    // MARK: Motion

    /// Fast at once, then settling: the tap has already happened.
    private static let out = CAMediaTimingFunction(controlPoints: 0.1, 0.8, 0.3, 1)

    private func grow(_ l: CALayer, _ time: Double, after: Double = 0) {
        let a = CABasicAnimation(keyPath: "transform.scale")
        a.fromValue = 0.12
        a.duration = time
        a.timingFunction = Self.out
        start(a, on: l, after)
    }

    /// Full for `hold` of the time, then away. It stays gone until the panel is cleared.
    private func fade(_ l: CALayer, _ time: Double, hold: Double, after: Double = 0) {
        l.opacity = 0
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [1, 1, 0]
        a.keyTimes = [0, NSNumber(value: hold), 1]
        a.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeInEaseOut)]
        a.duration = time
        start(a, on: l, after)
    }

    private func start(_ a: CAAnimation, on l: CALayer, _ after: Double) {
        a.beginTime = l.convertTime(CACurrentMediaTime(), from: nil) + after
        l.add(a, forKey: nil)
    }
}
