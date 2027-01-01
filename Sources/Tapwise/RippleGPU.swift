import AppKit
import Metal
import QuartzCore
import TapwiseCore

/// The ripples (Choice.rippleStyle), drawn point by point on the graphics chip, one frame for every refresh of the screen.
/// They follow what moves this way in the world: drag, weight, wobble, and no two taps alike.
/// The shader is compiled on the Mac itself, off the main thread; until it is ready TapRipple shows a plain ring.
final class RippleGPU {
    private struct Uniforms {
        var center: SIMD2<Float>
        var part: Float, radius: Float, style: Float, width: Float, strength: Float, seed: Float, time: Float
        var light: SIMD4<Float>, mid: SIMD4<Float>, dark: SIMD4<Float>
    }
    private struct Wave { let start: Double, time: Double; var look: Uniforms }

    /// Intel MacBook Pros with two graphics chips: the default is the strong one, and it would stay awake all day for a small ripple.
    private static let device = MTLCopyAllDevices().first(where: \.isLowPower) ?? MTLCreateSystemDefaultDevice()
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

    private var layer = RippleGPU.emptyLayer()
    private var waves: [Wave] = []
    private var stopTicking: (() -> Void)?
    private var drawing = false

    private static func emptyLayer() -> CAMetalLayer {
        let l = CAMetalLayer()
        l.device = device
        l.pixelFormat = .bgra8Unorm
        l.isOpaque = false
        return l
    }

    /// `after`: seconds until it starts. false: not ready, or no graphics chip to ask.
    func add(in view: NSView, at x: Double, radius: Double, time: Double, after: Double, colors: [SIMD4<Float>]) -> Bool {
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
                            seed: .random(in: 0...50), time: Float(time), light: colors[0], mid: colors[1], dark: colors[2])
        waves = waves.suffix(5) + [Wave(start: CACurrentMediaTime() + after, time: time, look: look)]
        if stopTicking == nil { tick(view) }
        return true
    }

    func clear() {
        waves = []
        stopTicking?()
        stopTicking = nil
        layer.removeFromSuperlayer()
        layer = Self.emptyLayer()  // the old one would show its last picture where the next ripple starts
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
        let looks = waves.filter { $0.start <= now }.map { w -> Uniforms in
            var u = w.look
            u.part = Float((now - w.start) / w.time)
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
    struct Look { float2 center; float part, radius, style, width, strength, seed, time; float4 light, mid, dark; };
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
    static float cloud(float2 p) { return noise(p) * 0.6 + noise(p * 2.1 + 7) * 0.28 + noise(p * 4.3 + 3) * 0.12; }
    // Slowed by drag: fast at once, and still drifting when it is gone, so it never arrives and stops.
    static float go(float t, float drag) { return (1 - exp(-drag * max(t, 0.0))) / (1 - exp(-drag)); }
    // No tap spreads the same way twice, and none is a perfect circle. About -0.5 to 0.5 around the middle.
    static float lean(float2 dir, float seed) {
        float a = atan2(dir.y, dir.x);
        return sin(a + seed * 5) * 0.22 + sin(2 * a + seed * 3) * 0.2 + sin(3 * a - seed * 7) * 0.1;
    }

    static float4 over(float4 a, float4 b) {  // b on top of a, both plain colors with an alpha
        float k = b.a + a.a * (1 - b.a);
        return k < 0.001 ? float4(0) : float4((b.rgb * b.a + a.rgb * a.a * (1 - b.a)) / k, k);
    }

    static float wave(constant Look &u) { return u.radius * (0.3 + 0.3 * u.part) * mix(1.0, u.width, 0.6); }  // from crest to crest
    // The water's height. Crests run forward through the group they travel in, stretch out and flatten.
    static float water(float2 p, constant Look &u) {
        float d = length(p), t = u.part, R = u.radius;
        float2 dir = d > 0.001 ? p / d : float2(0);
        float front = go(t, 1.6) * R;
        float hand = lean(dir, u.seed) * smoothstep(0.0, 0.3, d / R);
        d -= hand * front * 0.15;
        float len = wave(u), x = (d - front) / len;
        float group = x > 0 ? exp(-x * x * 3.4) : exp(-x * x * 1.7);  // steep in front, a softer tail behind
        float crest = cos(6.2832 * x - t * 4.5 + 0.8);
        float tired = exp(-t * 1.3) / sqrt(1 + 1.6 * front / R);
        // Where the finger was: pressed in, then bobbing up and down until it rests.
        float dip = -exp(-d * d / (R * R * 0.045)) * cos(t * 15) * exp(-t * 6);
        return (group * crest * tired * smoothstep(0.02, 0.2, front / R) * (1.4 + hand * 1.1) + dip * 0.55) * len;
    }

    // A small ball of glass or water: q runs from its middle (0) to its rim (1). Color, and how solid it is.
    static float4 bead(float2 q, float soft, constant Look &u) {
        float r = length(q), in = 1 - smoothstep(1 - soft, 1 + soft, r), rim = pow(saturate(r), 3.5);
        float away = saturate(dot(q, float2(0.6, 0.8)));  // light passes through and gathers on the far side
        float gather = smoothstep(0.35, 0.85, away) * (1 - smoothstep(0.82, 1.0, r));
        float2 g = q - float2(-0.36, -0.46);
        float glint = exp(-(dot(g, g) + 1.6 * pow(dot(g, float2(0.8, -0.6)) * 0.5, 2.0)) * 26);
        float3 c = mix(u.mid.rgb, u.dark.rgb, rim * 0.75);
        c = mix(c, u.light.rgb, gather * 0.9);
        float4 ball = over(float4(c, max(0.16 + 0.62 * rim, gather * 0.6)), float4(1, 1, 1, glint * 0.95));
        return float4(ball.rgb, ball.a * in);
    }

    fragment float4 ripple(Spot in [[stage_in]], constant Look &u [[buffer(0)]]) {
        float2 p = in.at.xy - u.center;
        float d = length(p), R = u.radius, t = u.part, age = t * u.time;
        float2 dir = d > 0.001 ? p / d : float2(0);
        float4 o = float4(u.mid.rgb, 0);
        if (d > R * 1.5) return float4(0);

        if (u.style < 0.5) {  // water, lit from the top left
            float h = water(p, u);
            float2 slope = float2(water(p + float2(1, 0), u) - h, water(p + float2(0, 1), u) - h) * 0.17;
            float steep = length(slope), lit = dot(-slope, float2(-0.62, -0.78));
            // One body of water, thick where the wave is, with no gap at its crests; only the light on it changes.
            float body = 1 - exp(-1.5 * length(float2(steep, h * 1.07 / wave(u))));
            float bright = 1 - exp(-max(lit, 0.0) * 2.2), deep = 1 - exp(-max(-lit, 0.0) * 2.2);
            float3 n = normalize(float3(-slope, 1)), mid = normalize(float3(-0.62, -0.78, 2.6));
            float shine = pow(saturate(dot(n, mid)), 140.0) * smoothstep(0.12, 0.4, steep);
            float3 c = mix(mix(u.mid.rgb, u.light.rgb, 0.35), u.light.rgb, bright);
            c = mix(c, u.dark.rgb, deep * 0.8);
            o = float4(c, body * (0.5 + 0.45 * max(bright, deep)));
            o = over(o, float4(1, 1, 1, shine * 0.9));
        } else if (u.style < 1.5) {  // prism: a soap film that wobbles, swirls and thins out until it opens
            float sway = cos(2 * atan2(p.y, p.x) + u.seed) * cos(age * 15) * exp(-age * 4.5) * 0.09;
            float r = max(go(t, 2.4) * R * (1 + lean(dir, u.seed) * 0.16 + sway), 1.0), q = d / r;
            float2 flow = p / R * 1.3 + u.seed;
            flow += (float2(noise(flow + t), noise(flow + 9 - t)) - 0.5) * 1.3;
            float thick = cloud(flow) * 1.5 + q * q * 0.55 - t * 0.7 + dir.y * 0.08;
            float3 film = 0.62 + 0.38 * cos(6.2832 * (thick + float3(0, 0.33, 0.67)));
            film = mix(film, u.mid.rgb, 0.18);
            float edge = R * 0.05 * u.width * (0.7 + noise(dir * 1.7 + u.seed + 4) * 0.9) * (1 - 0.5 * t), x = (d - r) / edge;
            float rim = exp(-x * x), body = (1 - smoothstep(-1.0, 0.6, x)) * (0.16 + 0.5 * pow(saturate(q), 3.0));
            float2 g = p / r - float2(-0.42, -0.55), g2 = p / r - float2(0.4, 0.58);
            float glint = exp(-(dot(g, g) + 2 * pow(dot(g, float2(0.6, 0.78)), 2.0) * 3) * 16) + 0.45 * exp(-dot(g2, g2) * 60);
            float open = smoothstep(0.0, 0.3, cloud(p / R * 1.9 + u.seed + 20) + 0.95 - t * 1.35 + q * 0.12);
            o = float4(mix(film, float3(1), saturate(glint) * 0.9), max(max(rim * 0.85, body), glint * 0.8 * step(q, 1.0)) * open);
        } else if (u.style < 2.5) {  // aurora: light folding over itself as it spreads
            float2 q = p / R * 0.85 + u.seed;
            float2 fold = float2(noise(q + t * 0.9), noise(q + 5.2 - t * 0.7)) - 0.5;
            float front = go(t, 2.0) * R * 0.88, w = R * (0.2 + 0.16 * t) * mix(1.0, u.width, 0.6);
            float x = (length(p + fold * (0.1 * R + 0.75 * front)) - front) / w, veil = noise(q * 1.8 + fold * 1.6 + float2(t, -t)) * 0.8 + 0.1;
            float a = x < 0 ? exp(-x * x * 0.4) : exp(-x * x * 1.3);
            float3 c = mix(u.mid.rgb, u.light.rgb, smoothstep(0.35, 0.68, veil));
            c = mix(c, u.dark.rgb, 0.45 * smoothstep(-0.2, 1.3, x));
            o = float4(c, a * (0.45 + 0.75 * smoothstep(0.25, 0.65, veil)) * exp(-t * 0.6));
        } else if (u.style < 3.5) {  // rings: three strokes of glass, each with its own hand, one after the other
            for (int i = 2; i >= 0; i--) {
                float own = u.seed + i * 11.3, s = t - i * 0.075;
                if (s <= 0) continue;
                float r = go(s, 2.1) * R * (1 - i * 0.27) * (1 + lean(dir, own) * 0.17);
                float w = (R * 0.058 - i * R * 0.01) * u.width * (0.45 + 1.1 * noise(dir * 1.3 + own + 3 + s)) * (1.15 - 0.75 * s);
                float x = (d - r) / max(w, 0.8), a = exp(-x * x * x * x) * (1 - smoothstep(0.25, 0.95 - i * 0.12, s)) * (1 - i * 0.2);
                float lit = dot(dir, float2(-0.62, -0.78)) * -clamp(x, -1.0, 1.0);
                float3 c = mix(u.mid.rgb, u.light.rgb, smoothstep(-0.1, 0.7, lit));
                c = mix(c, u.dark.rgb, smoothstep(0.05, 0.9, -lit) * 0.8);
                c = mix(c, float3(1), exp(-pow((x + 0.25) * 2.6, 2.0)) * pow(saturate(dot(dir, float2(-0.62, -0.78))), 3.0));
                o = over(o, float4(c, a * 0.95));
            }
        } else if (u.style < 4.5) {  // a drop: it lands, jiggles, and sinks away
            float land = 1 - exp(-age * 13) * cos(age * 19), sink = smoothstep(0.42, 1.0, t);
            float turn = atan2(p.y, p.x) - u.seed;
            float jelly = (cos(2 * turn) * cos(age * 23) * 0.10 + cos(3 * turn) * cos(age * 34 + 1) * 0.04) * exp(-age * 5.5);
            float r = max(R * 0.66 * land * (1 + jelly + lean(dir, u.seed) * 0.05) * (1 + 0.22 * sink), 1.0);
            o = bead(p / r, 1.5 / r + 0.25 * sink, u);
            // The wave it leaves in what it fell on.
            float s = max(t - 0.05, 0.0), ring = (d - R * (0.5 + 0.72 * go(s, 1.8)) * (1 + lean(dir, u.seed + 5) * 0.12)) / (R * 0.075 * u.width);
            o.a *= 1 - sink;
            o = over(float4(mix(u.mid.rgb, u.light.rgb, 0.4), exp(-ring * ring) * 0.55 * exp(-s * 3.4) * smoothstep(0.0, 0.1, s)), o);
        } else if (u.style < 5.5) {  // sparks: each thrown its own way, slowing, falling a little and burning out
            float hot = 0, cool = 0;
            for (int i = 0; i < 16; i++) {
                float a = hash(float2(i, u.seed)), b = hash(float2(u.seed, i + 3.7)), k = hash(float2(i * 1.7, u.seed + 9));
                float turn = (i + a * 1.3) * 6.2832 / 16 + u.seed, s = t - k * 0.05, span = 0.45 + 0.55 * k;
                if (s <= 0 || s >= span) continue;
                float2 way = float2(cos(turn), sin(turn)), fall = float2(0, R * 0.32);
                float far = R * (0.4 + 0.8 * b), old = max(s - 0.07 - 0.1 * b, 0.0);
                float2 head = way * far * go(s, 3.6) + fall * s * s, tail = way * far * go(old, 3.6) + fall * old * old;
                float2 line = head - tail, to = p - tail;
                float along = saturate(dot(to, line) / max(dot(line, line), 0.01)), left = 1 - s / span;
                float w = R * (0.02 + 0.024 * a) * u.width * sqrt(left) * (0.25 + 0.75 * along);
                float x = length(to - line * along) / max(w, 0.7);
                hot = max(hot, exp(-x * x * 1.6) * along * along * min(left * 3, 1.0));
                cool = max(cool, exp(-x * x * 0.45) * (0.15 + 0.85 * along) * min(left * 2.5, 1.0));
            }
            float flash = exp(-d * d / (R * R * 0.03)) * exp(-t * 16);
            float3 c = mix(mix(u.dark.rgb, u.mid.rgb, saturate(cool * 1.5)), u.light.rgb, saturate(hot * 0.9));
            o = float4(mix(c, float3(1), saturate(hot * hot * 0.55 + flash * 0.6)), max(max(hot, cool * 0.9), flash * 0.85));
        } else if (u.style < 6.5) {  // bubbles: let go one by one, swaying up, each popping when it is ready
            for (int i = 0; i < 9; i++) {
                float a = hash(float2(i, u.seed)), b = hash(float2(u.seed, i + 5.1)), k = hash(float2(i * 2.3, u.seed + 4));
                float s = t - 0.13 * k, end = 0.42 + 0.42 * b;
                if (s <= 0) continue;
                float turn = (i + a * 1.6) * 6.2832 / 9 + u.seed, pop = smoothstep(end, end + 0.07, s);
                float2 at = float2(cos(turn), sin(turn) * 0.8) * R * (0.15 + 0.75 * b) * go(s, 3.2);
                at += float2(sin(s * 9 + k * 6.3) * R * 0.05 * s * 2, -R * (0.35 + 0.5 * k) * s * (0.5 + s));
                float r = R * (0.055 + 0.12 * k * k + 0.02 * b) * sqrt(u.width) * (1 - exp(-s * 26)) * (1 + 0.4 * pop);
                float2 q = (p - at) / max(r, 0.5);
                if (dot(q, q) > 2.5) continue;
                q *= 1 + float2(0.07, -0.07) * sin(s * 24 + a * 6.3) * exp(-s * 3);
                float4 one = bead(q, 1.3 / max(r, 1.0), u);
                one.a *= (1 - pop) * mix(1.0, smoothstep(0.55, 0.95, length(q)), smoothstep(0.0, 0.4, pop));  // a film opens from its middle
                o = over(o, one);
            }
        } else {  // a glow: light that blooms and breathes out
            float2 q = p / R * 0.9 + u.seed;
            float drift = cloud(q + float2(t * 0.6, -t * 0.8)) - 0.5;
            float w = R * (0.28 + 0.42 * go(t, 2.6)) * (1 + drift * 0.55), x = d / w;
            float core = exp(-x * x * 5) * exp(-t * 5);
            float3 c = mix(mix(u.light.rgb, u.mid.rgb, smoothstep(0.1, 1.3, x + t * 0.5)), float3(1), core * 0.8);
            o = float4(c, max(exp(-x * x * 1.15) * 0.85 * exp(-t * 1.1), core));
        }
        // It shows from the first frame, and nothing is cut off at the end or at the edge of its window.
        float life = smoothstep(-0.02, 0.035, age) * (1 - smoothstep(0.55, 1.0, t)) * (1 - smoothstep(1.2, 1.5, d / R));
        float a = saturate(o.a * life * u.strength);
        a = saturate(a + (hash(in.at.xy) - 0.5) / 255 * step(0.004, a));  // no bands in the soft parts
        return float4(o.rgb * a, a);
    }
    """
}
