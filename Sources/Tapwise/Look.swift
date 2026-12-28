import AppKit
import SwiftUI
import TapwiseCore

/// What the user picked for a Look, read where it is drawn, so it changes on the screen at once.
struct LookStyle: DynamicProperty {
    let look: Look
    /// Without a color, where the glass can't be clear: black for the shelf, the page's own color for the window.
    let plain: Color
    @AppStorage private var storedStyle: Double
    @AppStorage private var storedColor: Double
    @AppStorage private var storedColor2: Double
    @AppStorage private var storedDirection: Double
    @AppStorage private var storedOpacity: Double
    @AppStorage private var storedOpacity2: Double
    @AppStorage private var storedCenter: Double
    @AppStorage private var own: Int
    @AppStorage private var own2: Int
    @Environment(\.accessibilityReduceTransparency) var noGlass
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ look: Look, plain: Color = .black) {
        self.look = look
        self.plain = plain
        func stored(_ c: Choice) -> AppStorage<Double> { AppStorage(wrappedValue: c.standard, c.key) }
        _storedStyle = stored(look.style)
        _storedColor = stored(look.color)
        _storedColor2 = stored(look.color2)
        _storedDirection = stored(look.direction)
        _storedOpacity = stored(look.opacity)
        _storedOpacity2 = stored(look.opacity2)
        _storedCenter = stored(look.center)
        _own = AppStorage(wrappedValue: Prefs.ownLookColors[0], look.ownKeys[0])
        _own2 = AppStorage(wrappedValue: Prefs.ownLookColors[1], look.ownKeys[1])
    }

    var style: Int { Int(look.style.valid(storedStyle)) }
    var color: Double { look.color.valid(storedColor) }
    var color2: Double { look.color2.valid(storedColor2) }
    var opacity: Double { look.opacity.valid(storedOpacity) }
    var opacity2: Double { look.opacity2.valid(storedOpacity2) }
    var direction: Int { Int(look.direction.valid(storedDirection)) }
    /// Changes with one click. Not the opacity: that follows the slider under the finger.
    var kind: [Double] { [Double(style), color, color2, Double(own), Double(own2), Double(direction), frosted ? 1 : 0] }
    var solid: Bool { contrast == .increased }
    /// No color at all is behind some of the words, only what the glass shows.
    var bare: Bool { style != 3 && !noGlass && !solid && (color == ShelfLook.none || style == 2 && color2 == ShelfLook.none) }
    /// Nothing at all is behind the words: a shadow right around them helps.
    var clear: Bool { bare && style == 0 && look.center.valid(storedCenter) == 0 }
    /// The colors are dark shades: light words go on them.
    var dark: Bool { !solid && (color != ShelfLook.none || style == 2 && color2 != ShelfLook.none) }
    var accent: Color { Color(nsColor: Theme.rgb(ShelfLook.accent(color, own: own))) }
    /// Glass, blur and solid.
    var fill: Color { shade(color, own, true) }
    var frosted: Bool { look.center.valid(storedCenter) == 1 }
    /// Apple's glass is really there: nothing of ours is drawn on it.
    var glass: Bool { style == 0 && !noGlass && !solid }
    /// The first color as thin as the user made it.
    var tint: Color? { color != ShelfLook.none ? fill.opacity(noGlass ? 1 : opacity) : nil }

    /// Each end as thin as the user made it. No color: the other one fades out.
    var gradient: Gradient {
        let first = shade(color, own, false), second = shade(color2, own2, false), clear = !noGlass
        let none = (color == ShelfLook.none, color2 == ShelfLook.none)
        return Gradient(colors: [none.0 ? clear ? (none.1 ? .clear : second.opacity(0)) : plain : first.opacity(clear ? opacity : 1),
                                 none.1 ? clear ? (none.0 ? .clear : first.opacity(0)) : plain : second.opacity(clear ? opacity2 : 1)])
    }
    /// Mixed the way eyes see it: the middle of two colors doesn't go gray.
    func gradient(from: UnitPoint, to: UnitPoint) -> AnyShapeStyle { AnyShapeStyle(.linearGradient(gradient.colorSpace(.perceptual), startPoint: from, endPoint: to)) }
    var ends: (from: UnitPoint, to: UnitPoint) { [(.top, .bottom), (.leading, .trailing), (.topLeading, .bottomTrailing)][direction] }

    private func shade(_ color: Double, _ own: Int, _ deep: Bool) -> Color {
        color == ShelfLook.none ? plain : Color(nsColor: Theme.rgb(ShelfLook.shade(color, own: own, deep: deep)))
    }
}

/// What the shelf, the window and the path box are made of. Liquid Glass is Apple's own, with nothing of ours under it, and a color is Apple's tint.
struct LookGlass<S: InsettableShape>: View {
    let look: LookStyle
    let shape: S

    var body: some View { ZStack { glass }.moves(with: look.kind) }

    @ViewBuilder private var glass: some View {
        let edge = shape.strokeBorder(.white.opacity(0.16))
        switch look.style {
        case _ where look.solid: shape.fill(look.plain).overlay(edge)
        case 2: shape.fill(.ultraThinMaterial).overlay(shape.fill(look.gradient(from: look.ends.from, to: look.ends.to))).overlay(edge)
        case 3: shape.fill(look.fill).overlay(edge)
        case _ where look.noGlass: shape.fill(look.fill).overlay(edge)
        case 0:
            Color.clear.glassPanel(shape, clear: !look.frosted, tint: look.tint)
        default: shape.fill(look.color == ShelfLook.none ? .regularMaterial : .ultraThinMaterial).overlay(shape.fill(look.tint ?? .clear)).overlay(edge)
        }
    }
}
