import AppKit
import Metal
import QuartzCore
import TapwiseCore

/// The ripples drawn point by point on the graphics chip, one frame for every refresh of the screen: water, prism, aurora.
/// The shader is compiled on the Mac itself, off the main thread; until it is ready TapRipple shows its rings.
final class RippleGPU {
    static let styles = 0.0...2.0  // of Choice.rippleStyle

    private struct Uniforms {
        var center: SIMD2<Float>
        var part: Float, radius: Float, style: Float, width: Float, strength: Float, seed: Float
        var light: SIMD4<Float>, mid: SIMD4<Float>, dark: SIMD4<Float>
    }
    private struct Wave { let start: Double, time: Double; var look: Uniforms }

    private static let device = MTLCreateSystemDefaultDevice()
    private static let queue = device?.makeCommandQueue()
    private static let work = DispatchQueue(label: "TouchSnap.ripple", qos: .userInteractive)
    private static var pipeline: MTLRenderPipelineState?  // main thread only
    private static var asked = false

    static func prepare() {
        guard !asked, let device else { return }
        asked = true
        work.async {
            guard let library = try? device.makeLibrary(source: shader, options: nil) else { return }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "cover")
            d.fragmentFunction = library.makeFunction(name: "ripple")
            let c = d.colorAttachments[0]!
            c.pixelFormat = .bgra8Unorm
            c.isBlendingEnabled = true  // colors arrive multiplied by their alpha
            c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            let made = try? device.makeRenderPipelineState(descriptor: d)
            DispatchQueue.main.async { pipeline = made }
        }
    }

    private let layer = CAMetalLayer()
    private var waves: [Wave] = []
    private var stopTicking: (() -> Void)?
    private var drawing = false

    init() {
        layer.device = Self.device
        layer.pixelFormat = .bgra8Unorm
        layer.isOpaque = false
    }

    /// false: not ready, or no graphics chip to ask.
    func add(in view: NSView, at x: Double, radius: Double, colors: [SIMD4<Float>]) -> Bool {
        guard Self.pipeline != nil, let root = view.layer else { return false }
        let scale = view.window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = view.bounds
        layer.contentsScale = scale
        layer.drawableSize = CGSize(width: view.bounds.width * scale, height: view.bounds.height * scale)
        if layer.superlayer !== root { root.addSublayer(layer) }
        CATransaction.commit()
        let look = Uniforms(center: SIMD2(Float(x * scale), Float(view.bounds.midY * scale)), part: 0, radius: Float(radius * scale),
                            style: Float(features.rippleStyle), width: Float(features.rippleWidth), strength: Float(features.rippleStrength),
                            seed: .random(in: 0...50), light: colors[0], mid: colors[1], dark: colors[2])
        waves = waves.suffix(5) + [Wave(start: CACurrentMediaTime(), time: features.rippleTime, look: look)]
        if stopTicking == nil { tick(view) }
        return true
    }

    func clear() {
        waves = []
        stopTicking?()
        stopTicking = nil
        layer.removeFromSuperlayer()
    }

    /// Once per refresh of the screen the ripple is on (120 times a second on a ProMotion display).
    private func tick(_ view: NSView) {
        if #available(macOS 14, *) {
            let link = view.displayLink(target: self, selector: #selector(refresh(_:)))
            link.add(to: .main, forMode: .common)
            stopTicking = { link.invalidate() }
        } else {
            let t = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.draw(at: CACurrentMediaTime()) }
            RunLoop.main.add(t, forMode: .common)
            stopTicking = { t.invalidate() }
        }
    }

    @available(macOS 14, *)
    @objc private func refresh(_ link: CADisplayLink) { draw(at: link.targetTimestamp) }

    /// The encoding waits for the screen, so it stays off the main thread, which handles the taps. A late frame is skipped.
    private func draw(at now: Double) {
        waves.removeAll { now - $0.start >= $0.time }
        guard !drawing, let pipeline = Self.pipeline else { return }
        drawing = true
        let looks = waves.map { w -> Uniforms in
            var u = w.look
            u.part = Float(max(0, now - w.start) / w.time)
            return u
        }
        Self.work.async { [layer] in
            autoreleasepool {
                if let target = layer.nextDrawable(), let buffer = Self.queue?.makeCommandBuffer() {
                    let pass = MTLRenderPassDescriptor()
                    pass.colorAttachments[0].texture = target.texture
                    pass.colorAttachments[0].loadAction = .clear
                    pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
                    if let e = buffer.makeRenderCommandEncoder(descriptor: pass) {
                        e.setRenderPipelineState(pipeline)
                        for var u in looks {
                            e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
                            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                        }
                        e.endEncoding()
                    }
                    buffer.present(target)
                    buffer.commit()
                }
            }
            DispatchQueue.main.async { self.drawing = false }
        }
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Look { float2 center; float part, radius, style, width, strength, seed; float4 light, mid, dark; };
    struct Spot { float4 at [[position]]; };

    vertex Spot cover(uint i [[vertex_id]]) {
        float2 q = float2((i << 1) & 2, i & 2);
        return { float4(q * 2 - 1, 0, 1) };
    }

    static float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
    static float noise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3 - 2 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
    }
    // The water's height: a few waves around a moving front.
    static float height(float d, float front, float len) {
        float x = (d - front) / len;
        return sin(x * 6.2832) * exp(-x * x * 0.9);
    }

    fragment float4 ripple(Spot in [[stage_in]], constant Look &u [[buffer(0)]]) {
        float2 p = in.at.xy - u.center;
        float d = length(p);
        float2 dir = d > 0.001 ? p / d : float2(0);
        // Quick at once, then ever slower; it melts away while still moving, so nothing stops or cuts off.
        float front = (1 - pow(1 - u.part, 3.0)) * u.radius;
        float life = (1 - smoothstep(0.3, 1.0, u.part)) * smoothstep(0.0, 0.06, u.part) * u.strength;
        float3 c; float alpha;

        if (u.style < 0.5) {  // water, lit from the top left
            float len = u.radius * 0.2 * u.width;
            float slope = (height(d + 1, front, len) - height(d, front, len)) * len * 0.22;
            float3 n = normalize(float3(-dir * slope * 1.7, 1)), light = normalize(float3(-0.55, -0.7, 0.55));
            float3 half_ = normalize(light + float3(0, 0, 1));
            float lit = dot(n.xy, light.xy);
            float x = (d - front) / len, amount = exp(-x * x * 0.6) * (1 - smoothstep(u.radius, u.radius * 1.45, d));
            float shine = saturate((pow(saturate(dot(n, half_)), 40.0) - pow(half_.z, 40.0)) * 2.2) * amount;
            // Tilted water shows its color all around; the light only decides how bright it is.
            c = mix(mix(u.dark.rgb, u.light.rgb, smoothstep(-0.22, 0.22, lit)), u.mid.rgb, 0.3);
            c = mix(c, float3(1), shine);
            alpha = max(min(length(n.xy) * 1.25, 0.8) * amount, shine);
        } else if (u.style < 1.5) {  // prism: a soap film, its colors turning with the angle and the thickness
            float r = max(front, 1.0), rim = u.radius * 0.07 * u.width, x = (d - r) / rim;
            float inside = 1 - smoothstep(r - rim, r + rim * 0.5, d);
            float turn = dir.x * 0.22 + dir.y * 0.3 + d / u.radius * 0.9 - u.part * 0.8 + u.seed;
            float3 rainbow = 0.5 + 0.5 * cos(6.2832 * (turn + float3(0, 0.33, 0.67)));
            c = mix(rainbow, u.mid.rgb, 0.3);
            float band = exp(-x * x * 0.8), glint = exp(-x * x * 3.5) * pow(saturate(dot(dir, normalize(float2(-0.6, -0.8)))), 6.0);
            c = mix(c, float3(1), glint);
            alpha = max(max(band * 0.9, inside * 0.42 * smoothstep(0.1, 1.0, d / r)), glint);
        } else {  // aurora: a curtain of light with a moving edge
            float n = mix(0.5, noise(dir * 1.3 + u.seed + u.part * 1.2), smoothstep(0.0, 0.7, d / max(front, 1.0)));
            float edge = front * (0.78 + 0.3 * n), w = max(u.radius * (0.16 + 0.2 * n) * u.width, 1.0), x = (d - edge) / w;
            // Drifting through the plane, not around the middle, so no rays meet there.
            float2 q = p / u.radius * 1.4 + u.seed;
            float cloud = noise(q + float2(u.part * 1.5, -u.part)) * 0.7 + noise(q * 2.3 - u.part * 2) * 0.3;
            c = mix(u.mid.rgb, u.light.rgb, smoothstep(0.25, 0.7, cloud));
            c = mix(c, u.dark.rgb, 0.35 * smoothstep(0.0, 1.2, x));
            alpha = (d < edge ? exp(-x * x * 0.35) : exp(-x * x * 3.0)) * 0.9;
        }
        alpha *= life;
        return float4(c * alpha, alpha);
    }
    """
}
