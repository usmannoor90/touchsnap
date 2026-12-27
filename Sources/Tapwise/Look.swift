import AppKit
import SwiftUI
import TapwiseCore

/// What the user picked for a Look, read where it is drawn, so it changes on the screen at once.
struct LookStyle: DynamicProperty {
    let look: Look
    /// Without a color, where the glass can't be clear: black for the shelf, the page's own color for the window.
    let plain: Color
    /// How much of `plain` is behind the words without a color. The window has more and smaller words than the shelf.
    let veil: Double
    @AppStorage private var storedStyle: Double
    @AppStorage private var storedColor: Double
    @AppStorage private var storedColor2: Double
    @AppStorage private var storedDirection: Double
    @AppStorage private var storedDark: Double
    @AppStorage private var storedOpacity: Double
    @AppStorage private var storedCenter: Double
    @AppStorage private var own: Int
    @AppStorage private var own2: Int
    @Environment(\.accessibilityReduceTransparency) var noGlass
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ look: Look, plain: Color = .black, veil: Double = 0) {
        self.look = look
        self.plain = plain
        self.veil = veil
        func stored(_ c: Choice) -> AppStorage<Double> { AppStorage(wrappedValue: c.standard, c.key) }
        _storedStyle = stored(look.style)
        _storedColor = stored(look.color)
        _storedColor2 = stored(look.color2)
        _storedDirection = stored(look.direction)
        _storedDark = stored(look.dark)
        _storedOpacity = stored(look.opacity)
        _storedCenter = stored(look.center)
        _own = AppStorage(wrappedValue: Prefs.ownLookColors[0], look.ownKeys[0])
        _own2 = AppStorage(wrappedValue: Prefs.ownLookColors[1], look.ownKeys[1])
    }

    var style: Int { Int(look.style.valid(storedStyle)) }
    var color: Double { look.color.valid(storedColor) }
    var color2: Double { look.color2.valid(storedColor2) }
    var solid: Bool { contrast == .increased }
    var ends: (UnitPoint, UnitPoint) { [(.top, .bottom), (.leading, .trailing), (.topLeading, .bottomTrailing)][Int(look.direction.valid(storedDirection))] }
    /// No color at all is behind some of the words, only what the glass shows.
    var bare: Bool { style != 3 && !noGlass && !solid && (color == ShelfLook.none || style == 2 && color2 == ShelfLook.none) }
    /// The colors are dark shades: light words go on them.
    var dark: Bool { !solid && (color != ShelfLook.none || style == 2 && color2 != ShelfLook.none) }
    /// The user picks the blur on its own (Center). Not for the path box: there it goes with the shade.
    var centered: Bool { [Look.shelf, .window].contains { $0.center.key == look.center.key } }
    private var cleared: Double { bare && style == 0 && centered ? 1 - look.center.valid(storedCenter) : 0 }
    /// How much of the blur behind the words the user took away: 0 is all of it there.
    var clearness: Double { bare && style == 0 && !centered && veil > 0 ? 1 - min(darkness / veil, 1) : cleared }
    var darkness: Double { drawn(look.dark.valid(storedDark)) }
    /// How much of the color, or of `plain` without one, is there with this `dark`.
    func drawn(_ dark: Double) -> Double {
        color == ShelfLook.none ? lookShade(dark, veil: veil) * (1 - 0.45 * cleared) : lookOpacity(dark, black: color == ShelfLook.black, veil: veil)
    }
    var opacity: Double { look.opacity.valid(storedOpacity) }
    var accent: Color { Color(nsColor: Theme.rgb(ShelfLook.accent(color, own: own))) }
    func first(deep: Bool) -> Color { shade(color, own, deep) }
    var second: Color { shade(color2, own2, false) }
    private func shade(_ color: Double, _ own: Int, _ deep: Bool) -> Color {
        color == ShelfLook.none ? plain : Color(nsColor: Theme.rgb(ShelfLook.shade(color, own: own, deep: deep)))
    }
}

/// What the shelf and the window are made of. Glass and blur are darker behind the words, so they read over a white page or
/// other text too; glass stays clear towards the edge, where it bends what is behind it.
struct LookGlass<S: InsettableShape>: View {
    let look: LookStyle
    let shape: S
    /// Panels for the words, when they need less than the whole shape: the rest is clear glass.
    var words: AnyShape?

    var body: some View {
        let edge = shape.strokeBorder(.white.opacity(0.16)), dark = look.first(deep: true).opacity(look.darkness)
        switch look.style {
        case _ where look.solid: shape.fill(look.plain).overlay(edge)
        case 2:
            // No color: the other one fades out over the blur.
            let clear = !look.noGlass, page = look.plain.opacity(look.veil)
            let colors = [clear && look.color == ShelfLook.none ? (look.veil > 0 ? page : look.second.opacity(0)) : look.first(deep: false),
                          clear && look.color2 == ShelfLook.none ? (look.veil > 0 ? page : look.first(deep: false).opacity(0)) : look.second]
            shape.fill(.ultraThinMaterial).overlay(shape.fill(LinearGradient(colors: colors, startPoint: look.ends.0, endPoint: look.ends.1)).opacity(clear ? look.opacity : 1)).overlay(edge)
        case 3: shape.fill(look.first(deep: true)).overlay(edge)
        case _ where look.noGlass: shape.fill(look.first(deep: true)).overlay(edge)
        case 0:
            ZStack {
                if let words {
                    words.fill(.ultraThinMaterial).opacity(1 - look.clearness)
                    words.fill(dark)
                    words.stroke(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.08), .white.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing))
                } else {
                    Rectangle().fill(.ultraThinMaterial).mask(shape.inset(by: 9).fill(.black.opacity(1 - look.clearness)).blur(radius: 5))
                    shape.inset(by: 6).fill(dark).blur(radius: 5)
                }
            }
            .clipShape(shape).glassPanel(shape, clear: true)
        default: shape.fill(.ultraThinMaterial).overlay(shape.fill(dark)).overlay(edge)
        }
    }
}

/// How the TouchSnap window looks. The window itself shows each change.
struct AppearancePage: View {
    var body: some View {
        PageScaffold(page: .appearance, summary: "How this window looks. Pick something, and the window changes at once.") {
            LookSections(look: .window, veil: 0.72, name: "window", standard: "Liquid Glass without a color") { EmptyView() }
        }
    }
}

extension View {
    /// Shows this over something colorful, so the glass shows. Only to look at.
    func lookPreview(_ label: String) -> some View {
        environment(\.colorScheme, .dark)
            .padding(.vertical, 16).frame(maxWidth: .infinity, minHeight: 192)
            .background {
                Wallpaper().overlay { Circle().fill(Color(nsColor: Theme.rgb(0xF08A5B))).frame(width: 110).offset(x: -150, y: 36) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .padding(.vertical, 4)
    }
}

/// Everything a Look can be, with a live one on top.
struct LookSections<Preview: View>: View {
    let name: String, standard: String
    let look: LookStyle
    @ViewBuilder let preview: Preview

    /// `veil`: the same as where the look is drawn, so Opacity shows the real number.
    init(look: Look, veil: Double = 0, name: String, standard: String, @ViewBuilder preview: () -> Preview) {
        self.name = name
        self.standard = standard
        self.look = LookStyle(look, veil: veil)
        self.preview = preview()
    }

    var body: some View {
        let l = look.look, style = look.style
        Section {
            preview
            HStack(spacing: 8) {
                ForEach(l.style.options, id: \.value) { o in
                    PictureTile(title: o.label, picked: style == Int(o.value), action: { Prefs.set(l.style, o.value) }) {
                        Image(systemName: ["drop.fill", "circle.dotted", "circle.righthalf.filled", "circle.fill"][Int(o.value)]).font(.title2).frame(height: 26)
                    }
                }
            }
            .padding(.vertical, 4)
            if look.solid {
                note("Increase Contrast is on in macOS, so the \(name) stays plain.")
            } else if look.noGlass, style < 2 {
                note("Reduce Transparency is on in macOS, so the \(name) stays solid.")
            }
            if style < 2, look.color != ShelfLook.none || look.veil > 0, !look.noGlass, !look.solid { OpacityRow(l.dark, drawn: look.drawn) }
            if #available(macOS 26.0, *), style == 0, look.color == ShelfLook.none, !look.noGlass, look.centered { ChoiceRow(l.center) }  // the frosted one before it is always blurred
            if style == 2 {
                ChoiceRow(l.direction)
                if !look.noGlass, !look.solid { OpacityRow(l.opacity) { $0 } }
            }
        } header: {
            if Preview.self != EmptyView.self { Text("How it looks") }  // else the page's own title says it
        }
        Section(style == 2 ? "First color" : "Color") { LookColors(choice: l.color, clear: style != 3 || l.color.key == Look.window.color.key, ownKey: l.ownKeys[0], own: Prefs.ownLookColors[0]) }
        if style == 2 { Section("Second color") { LookColors(choice: l.color2, clear: true, ownKey: l.ownKeys[1], own: Prefs.ownLookColors[1]) } }
        Section {
            HStack {
                RowText("Reset the look", "Puts the \(name) back to \(standard).").accessibilityElement(children: .combine)
                Spacer()
                Button("Reset Look") { Prefs.reset(l) }
            }
        }
    }

    private func note(_ text: String) -> some View { Text(text).font(.callout).foregroundStyle(Theme.quiet) }
}

/// A slider for how much of the color covers what is behind.
private struct OpacityRow: View {
    let choice: Choice
    let drawn: (Double) -> Double  // how much of the color a value gives, 0 to 1: the knob and the number show that
    @AppStorage private var value: Double

    init(_ choice: Choice, drawn: @escaping (Double) -> Double) {
        self.choice = choice
        self.drawn = drawn
        _value = AppStorage(wrappedValue: choice.standard, choice.key)
    }

    var body: some View {
        let shown = drawn(choice.valid(value)), percent = shown.formatted(.percent.precision(.fractionLength(0)))
        HStack(spacing: 14) {
            RowText(choice.title, choice.detail)
            Spacer(minLength: 0)
            Slider(value: Binding(get: { shown }, set: { new in
                let near = choice.options.map(\.value).min { abs(drawn($0) - new) < abs(drawn($1) - new) }!
                if near != value { Prefs.set(choice, near) }
            }), in: drawn(choice.options.first!.value)...drawn(choice.options.last!.value)) { Text(choice.title) }
                .labelsHidden().frame(width: 150).accessibilityValue(percent).accessibilityHint(choice.detail)
            Text(percent).monospacedDigit().foregroundStyle(Theme.quiet).frame(width: 42, alignment: .trailing).accessibilityHidden(true)
        }
    }
}

private struct LookColors: View {
    let choice: Choice
    let clear: Bool  // a solid shelf can't be: it is black then
    @AppStorage private var color: Double
    @AppStorage private var own: Int

    init(choice: Choice, clear: Bool, ownKey: String, own: Int) {
        self.choice = choice
        self.clear = clear
        _color = AppStorage(wrappedValue: choice.standard, choice.key)
        _own = AppStorage(wrappedValue: own, ownKey)
    }

    var body: some View {
        let mine = Double(RippleColor.own.rawValue), stored = choice.valid(color), picked = !clear && stored == ShelfLook.none ? ShelfLook.black : stored
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: clear ? 6 : 5), spacing: 12) {
            ForEach(choice.options.filter { $0.value != mine && (clear || $0.value != ShelfLook.none) }, id: \.value) { o in
                if o.value == ShelfLook.none {
                    Swatch(title: o.label, fill: AnyShapeStyle(.clear), picked: picked == o.value, help: "Clear, without a tint", check: .primary) { Prefs.set(choice, o.value) }
                        .overlay(alignment: .top) { if picked != o.value { Image(systemName: "line.diagonal").font(.system(size: 22, weight: .light)).foregroundStyle(Theme.quiet).frame(height: 42).allowsHitTesting(false) } }
                } else {
                    Swatch(title: o.label, fill: RippleColor(rawValue: Int(o.value)).map(swatchFill) ?? AnyShapeStyle(.black), picked: picked == o.value) { Prefs.set(choice, o.value) }
                }
            }
            OwnSwatch(hex: Binding(get: { own }, set: { own = $0; Prefs.set(choice, mine) }), picked: picked == mine) { Prefs.set(choice, mine) }
        }
        .padding(.vertical, 6)
    }
}
