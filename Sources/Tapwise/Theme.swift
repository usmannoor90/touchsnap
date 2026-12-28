import AppKit
import SwiftUI
import TapwiseCore

/// TouchSnap's look: a calm, neutral page. Green only where something is on, done or just worked. See DESIGN.md.
enum Theme {
    /// Icons, switches and "done" marks.
    static let green = Color(nsColor: nsGreen)
    /// Switches: dark enough for their white knob.
    static let knobGreen = Color(nsColor: dynamic(0x0B7148, 0x1F9A68))
    static let nsGreen = dynamic(0x0B7148, 0x4FD39A)
    /// Behind white text.
    static let fill = Color(nsColor: dynamic(0x0B7148, 0x147A52))
    /// Needs you.
    static let amber = Color(nsColor: dynamic(0x9A4B00, 0xFFB35C))
    /// Help text: 4.5:1 or better on every card (macOS's own secondary gray is fainter), and plain text color with Increase Contrast.
    static let quiet = Color(nsColor: NSColor(name: nil) { a in
        if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast { return .labelColor }
        return a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? rgb(0xAEB4BA) : rgb(0x555B62)
    })
    static let page = Color(nsColor: dynamic(0xF4F5F6, 0x101214))
    /// What is picked: a card that lies on the page.
    static let picked = Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.13) : .white })
    /// Words on the dark pill and the path box, and what is drawn on their light buttons.
    static let cream = Color(nsColor: rgb(0xF3EBD6)), ink = Color(nsColor: rgb(0x06291C))
    /// The drawings: what they stand on, the silver trackpad, and words and fingers on it.
    static let stage = Color(nsColor: dynamic(0xE6E8EA, 0x26292D)), text = Color(nsColor: rgb(0x101214))
    static let silver = [Color(nsColor: dynamic(0xFFFFFF, 0x565C62)), Color(nsColor: dynamic(0xE4E7E9, 0x3B4046))]
    static let finger = Color(nsColor: dynamic(0x101214, 0xF5F6F7))
    static let file = Color(nsColor: rgb(0x4F93D2)), folder = Color(nsColor: rgb(0x6CB5EA))
    /// On the pill: cut and waiting (like the Finder badge), and done.
    static let pending = Color(nsColor: rgb(0xFFB35C))
    static let mint = Color(nsColor: rgb(0xA5F3CB))

    /// Everything here starts with a click or a key, so nothing bounces.
    static let motion = Animation.spring(response: 0.35, dampingFraction: 1)
    static func motion(reduced: Bool) -> Animation { reduced ? .easeInOut(duration: 0.15) : motion }

    static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1)
    }
    private static func dynamic(_ light: Int, _ dark: Int) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? rgb(dark) : rgb(light) }
    }
}

/// The keyboard and VoiceOver can't point at things: show plain, always-visible controls.
var needsPlainControls: Bool { NSApp.isFullKeyboardAccessEnabled || NSWorkspace.shared.isVoiceOverEnabled }

/// The light on the glass follows the day: low and warm in the morning, high at noon, amber in the evening, dim at night.
struct Daylight {
    let x: Double, y: Double  // where the light is, as a part of the card; never behind the text on the left
    let color: NSColor, strength: Double

    init(_ date: Date = Date()) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
        let sun = sin((hour - 6) / 12 * .pi)  // 0 at 6 and 18 o'clock, 1 at noon, below 0 at night
        x = 0.78 - 0.12 * cos((hour - 6) / 12 * .pi)
        y = sun > 0 ? 0.75 - 0.6 * sun : 0.25
        let low = max(1 - abs(sun) / 0.6, 0)  // near sunrise and sunset
        let warm = Theme.rgb(hour < 12 ? 0xFFE2A8 : 0xFFB98A)
        color = Theme.rgb(sun < 0 ? 0xA9C4E8 : 0xDCE6EE).blended(withFraction: low, of: warm) ?? warm
        strength = sun < 0 ? 0.14 + 0.08 * low : 0.22
    }
}

/// TouchSnap's signature: dark water that answers a tap. At rest it holds the rings of the last one, without color.
/// Each `pulse` sends a green wave through them, shaped by its gesture: a tap spreads out, two fingers make two
/// waves that cross, and a drop closes in. Reduce Motion: the rings stay still.
struct TapBackdrop: View {
    var pulse = 0
    var kind = GestureKind.click
    @StateObject private var waves = Box<[Wave]>([])
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let length = 1.6
    private struct Wave { let start: Date, kind: GestureKind }

    var body: some View {
        LinearGradient(colors: [0x2A2F34, 0x17191C, 0x0B0C0E].map { Color(nsColor: Theme.rgb($0)) },
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                if waves.value.isEmpty { rings([]) } else {
                    TimelineView(.animation) { ctx in
                        rings(waves.value.map { (min(max(ctx.date.timeIntervalSince($0.start) / Self.length, 0), 1), $0.kind) })
                    }
                }
            }
            .accessibilityHidden(true)
            .onChange(of: pulse) { _ in
                guard !reduceMotion else { return }
                waves.value = waves.value.suffix(3) + [Wave(start: Date(), kind: kind)]
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.length) {
                    waves.value.removeAll { Date().timeIntervalSince($0.start) >= Self.length }
                }
            }
    }

    /// `waves`: how far along each one is, 0 to 1.
    private func rings(_ waves: [(t: Double, kind: GestureKind)]) -> some View {
        let day = Daylight()
        return Canvas { g, size in
            let c = CGPoint(x: size.width * day.x, y: size.height * day.y), step = size.height * 0.24
            let reach = size.width * 0.95, glow = waves.map { 1 - $0.t }.max() ?? 0
            g.fill(Path(CGRect(origin: .zero, size: size)),
                   with: .radialGradient(Gradient(colors: [Self.lit(day.color, glow).opacity(day.strength + 0.2 * glow), .clear]),
                                         center: c, startRadius: 0, endRadius: size.height * 1.1))
            /// How much the waves lift a ring `rest` away from its centre.
            func lift(_ rest: Double, _ waves: [(t: Double, kind: GestureKind)]) -> Double {
                min(waves.reduce(0) { sum, w in
                    // Slowed by drag; behind the wave (a drop's runs inward) a ring dips below its rest before it settles.
                    let gone = (1 - exp(-1.8 * w.t)) / (1 - exp(-1.8))
                    let front = reach * (w.kind == .drag ? (1 - gone) * 0.6 : gone)
                    let near = (w.kind == .drag ? front - rest : rest - front) / (step * 1.1)
                    return sum + exp(-near * near * (near > 0 ? 1 : 0.45)) * cos(min(near, 0) * 1.7) * (w.kind == .drag ? min(w.t * 4, 1) * min((1 - w.t) * 4, 1) : 1 - w.t)
                }, 1)
            }
            let two = waves.filter { $0.kind == .rightClick }
            let other = CGPoint(x: size.width * (day.x - 0.5), y: size.height * (1 - day.y))
            var rest = step
            while rest < reach {
                ring(g, c, rest, step, size, max(0.5 - 0.85 * rest / reach, 0), lift(rest, waves), day.color)
                if !two.isEmpty { ring(g, other, rest, step, size, 0, lift(rest, two), day.color) }
                rest += step
            }
        }
    }

    /// Green as far as a wave lifts it.
    private static func lit(_ light: NSColor, _ wave: Double) -> Color {
        Color(nsColor: light.blended(withFraction: min(max(wave * 1.6, 0), 1), of: Theme.rgb(0x4FD39A)) ?? light)
    }

    /// Pressed into the glass: lit on the side facing the light, dark on the other.
    private func ring(_ g: GraphicsContext, _ c: CGPoint, _ rest: Double, _ step: Double, _ size: CGSize,
                      _ still: Double, _ wave: Double, _ light: NSColor) {
        let strength = still + 0.5 * wave
        guard strength > 0.01 else { return }
        let r = rest + step * 0.3 * wave
        let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        let from = CGPoint(x: c.x - r * 0.7, y: c.y - r * 0.7), to = CGPoint(x: c.x + r * 0.7, y: c.y + r * 0.7)
        g.stroke(ring, with: .linearGradient(Gradient(colors: [.black.opacity(strength * 0.5), Self.lit(light, wave).opacity(strength)]),
                                             startPoint: from, endPoint: to), lineWidth: size.height * (0.03 + 0.03 * wave))
        g.stroke(ring, with: .linearGradient(Gradient(colors: [.white.opacity(strength * 0.25), .white.opacity(strength)]),
                                             startPoint: from, endPoint: to), lineWidth: 1)
    }
}

private struct Moves<V: Equatable>: ViewModifier {
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View { content.animation(Theme.motion(reduced: reduceMotion), value: value) }
}

/// A new page comes up a little; the old one makes room at once, so words never lie over words.
private struct Arrive: ViewModifier {
    let here: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View { content.offset(y: here || reduceMotion ? 0 : 14).opacity(here ? 1 : 0) }
}

extension AnyTransition {
    static let arrive = asymmetric(insertion: .modifier(active: Arrive(here: false), identity: Arrive(here: true)), removal: .identity)
}

/// Answers a press the moment it starts.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .brightness(configuration.isPressed ? -0.06 : 0)
            .animation(Theme.motion(reduced: reduceMotion), value: configuration.isPressed)
    }
}

extension View {
    /// Liquid Glass from macOS 26, the older frosted material before it.
    @ViewBuilder func glassPanel(_ shape: some Shape, clear: Bool = false, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect((clear ? Glass.clear : .regular).tint(tint), in: shape)
        } else {
            background(tint ?? .clear, in: shape).background(.ultraThinMaterial, in: shape)
        }
    }

    @ViewBuilder func glassButtons() -> some View {
        if #available(macOS 26.0, *) { buttonStyle(ClearGlassButton()) } else { buttonStyle(.bordered) }
    }

    func greenSwitch() -> some View { toggleStyle(.switch).tint(Theme.knobGreen) }

    /// Play turns into pause, instead of swapping.
    @ViewBuilder func morphingSymbol() -> some View {
        if #available(macOS 14.0, *) { contentTransition(.symbolEffect(.replace)) } else { self }
    }

    /// Moves to how it looks with the new `value`, everywhere at the same pace.
    func moves(with value: some Equatable) -> some View { modifier(Moves(value: value)) }

    /// What moves in here moves as one: a new word goes along with the ones that were there.
    @ViewBuilder func together() -> some View {
        if #available(macOS 14.0, *) { geometryGroup() } else { self }
    }

    /// The one main action on a page.
    @ViewBuilder func mainButton() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glassProminent).tint(Theme.fill)
        } else {
            buttonStyle(.borderedProminent).tint(Theme.fill)
        }
    }

    /// The silver trackpad under a symbol on the dark status card.
    func silverPad(_ radius: CGFloat) -> some View {
        background(LinearGradient(colors: [.white, Color(white: 0.84)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// The blue desktop of the website and the films, behind everything we draw.
struct Wallpaper: View {
    var body: some View { Canvas { g, size in Self.draw(g, in: CGRect(origin: .zero, size: size)) } }

    static func draw(_ g: GraphicsContext, in r: CGRect) {
        let sky = [0xF7E3B4, 0xA9D3EE, 0x4F8FD0].map { Color(nsColor: Theme.rgb($0)) }
        g.fill(Path(r), with: .linearGradient(Gradient(colors: sky), startPoint: r.origin, endPoint: CGPoint(x: r.maxX, y: r.maxY)))
        for (i, color) in [0x8FC3EA, 0x5A9BD8, 0x356FB5, 0x23508C, 0x16335F].enumerated() {
            let n = Double(i)
            g.fill(Path { p in
                p.move(to: CGPoint(x: r.minX, y: r.maxY))
                for x in stride(from: 0.0, through: 1, by: 0.025) {
                    p.addLine(to: CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * (0.08 + 0.19 * n + 0.11 * sin(x * 5.2 + n * 1.9) + 0.055 * sin(x * 9 - n))))
                }
                p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            }, with: .color(Color(nsColor: Theme.rgb(color)).opacity(0.9)))
        }
    }
}

/// Glass without the window's green tint, which would fill every button.
@available(macOS 26.0, *)
struct ClearGlassButton: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(.glass).tint(nil as Color?)
    }
}

/// A setting's name and what it does.
struct RowText: View {
    let title: String, detail: String
    init(_ title: String, _ detail: String) { self.title = title; self.detail = detail }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).fontWeight(.medium)
            Text(detail).font(.callout).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }
}
