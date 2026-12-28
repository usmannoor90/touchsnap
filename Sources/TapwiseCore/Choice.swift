import CoreGraphics

/// A setting with a few named values, shown as a pop-up menu. The standard value
/// is whatever Features starts with.
public struct Choice {
    public let key: String, title: String, detail: String, symbol: String
    public let options: [(label: String, value: Double)]
    let path: WritableKeyPath<Features, Double>

    public var standard: Double { Features()[keyPath: path] }
    var current: Double { features[keyPath: path] }
    /// The stored value if it's one we offer, else the standard one.
    public func valid(_ stored: Double?) -> Double {
        options.contains { $0.value == stored } ? stored! : standard
    }
    public func apply(_ stored: Double?) { features[keyPath: path] = valid(stored) }

    public static let doubleTap = Choice(
        key: "doubleTapGap", title: "Double-tap speed",
        detail: "How long TouchSnap waits for the next tap. Choose Slow if your double-taps often count as two single taps.",
        symbol: "timer",
        options: [("Fast", 0.28), ("Normal", DOUBLE_TAP_MAX_GAP), ("Slow", 0.48)], path: \.doubleTapGap)
    public static let typing = Choice(
        key: "typingGuard", title: "Ignore taps while typing",
        detail: "Taps this soon after a key press don\u{2019}t click, so a palm can\u{2019}t move the text cursor. Turn it off if you tap right after typing, as in games.",
        symbol: "keyboard",
        options: [("Off", 0), ("Normal (0.3 s)", TYPING_COOLDOWN), ("Long (0.6 s)", 0.6)], path: \.typingGuard)
    public static let dragTiming = Choice(
        key: "dragWindow", title: "Time to start a drag",
        detail: "How soon after the tap your finger must be back down. Choose a longer time if drags only start sometimes. With a longer time, moving the cursor right after a tap can drag by accident.",
        symbol: "stopwatch",
        options: [("Normal", DRAG_ARM_WINDOW), ("Relaxed", 0.20), ("Very relaxed", 0.25)], path: \.dragWindow)
    public static let keepDragKey = Choice(
        key: "keepDragKey", title: "Keep dragging while you hold",
        detail: "For long drags: hold this key and lift, and the item stays with the cursor. Put your finger back down to carry on, and let go of the key to drop. Apps see the key too: \u{2325} makes Finder copy.",
        symbol: "arrow.left.and.right",
        options: [("Off", 0), ("fn (\u{1F310})", flag(.maskSecondaryFn)), ("\u{21E7} Shift", flag(.maskShift)),
                  ("\u{2325} Option", flag(.maskAlternate)), ("\u{2318} Command", flag(.maskCommand))], path: \.keepDragKey)
    public static let rippleColor = Choice(
        key: "rippleColor", title: "Color", detail: "", symbol: "paintpalette",
        options: RippleColor.allCases.map { ($0.title, Double($0.rawValue)) }, path: \.rippleColor)
    public static let rippleStyle = Choice(
        key: "rippleStyle", title: "Animation", detail: "What spreads from the pointer.", symbol: "circle.circle",
        options: [("Water", 0), ("Prism", 1), ("Aurora", 2), ("Rings", 3), ("Glass drop", 4), ("Spark", 5), ("Bubbles", 6), ("Glow", 7)], path: \.rippleStyle)
    public static let rippleSize = Choice(
        key: "rippleSize", title: "Size", detail: "How far it spreads.", symbol: "arrow.up.left.and.arrow.down.right",
        options: [("Small", 38), ("Medium", 60), ("Large", 92)], path: \.rippleSize)
    public static let rippleTime = Choice(
        key: "rippleTime", title: "Speed", detail: "How long it stays. Your tap always clicks at once.", symbol: "timer",
        options: [("Quick", 0.5), ("Normal", 0.85), ("Calm", 1.4)], path: \.rippleTime)
    public static let rippleWidth = Choice(
        key: "rippleWidth", title: "Thickness", detail: "Of its lines and bubbles.", symbol: "lineweight",
        options: [("Thin", 0.55), ("Normal", 1), ("Bold", 1.8)], path: \.rippleWidth)
    public static let rippleStrength = Choice(
        key: "rippleStrength", title: "Strength", detail: "Soft lets what\u{2019}s behind show through.", symbol: "circle.lefthalf.filled",
        options: [("Soft", 0.45), ("Medium", 0.7), ("Full", 1)], path: \.rippleStrength)
    public static let ripple = [rippleColor, rippleStyle, rippleSize, rippleTime, rippleWidth, rippleStrength]
    public static let shelfPlace = Choice(
        key: "shelfPlace", title: "Where the shelf opens", detail: "", symbol: "tray",
        options: [("Top of the screen", 0), ("Side bar", 1), ("Floating pill", 2)], path: \.shelfPlace)
    public static let pathReturn = Choice(
        key: "pathReturn", title: "Return opens a folder in", detail: "The other two stay in the box, on \u{2318}Return and \u{21E7}Return.", symbol: "return",
        options: [("This window", 0), ("New tab", 1), ("New window", 2)], path: \.pathReturn)
    public static let pathShows = Choice(
        key: "pathShows", title: "The list shows", detail: "With folders only, a file still opens when you paste its path.", symbol: "list.bullet",
        options: [("Folders and files", 0), ("Folders only", 1)], path: \.pathShows)
    public static let pathRows = Choice(
        key: "pathRows", title: "List size", detail: "How much you see at once. You can always scroll to the rest.", symbol: "arrow.up.and.down",
        options: [("Small", 4.5), ("Medium", 7.5), ("Large", 11.5)], path: \.pathRows)
    public static let path = [pathReturn, pathShows, pathRows]
    public static let all = [doubleTap, typing, dragTiming, keepDragKey, shelfPlace] + path + Look.shelf.all + Look.window.all + Look.path.all + ripple

    private static func flag(_ f: CGEventFlags) -> Double { Double(f.rawValue) }
}

/// What a Look's settings are set to.
public struct LookValues: Equatable { var style = 0.0, color = ShelfLook.black, color2 = 0.0, direction = 0.0, opacity = 0.75, opacity2 = 0.75, center = 1.0 }

/// The settings for how something made of glass looks: the shelf, TouchSnap's window, or the Go to Path box.
public struct Look {
    /// `opacity` belongs to the first color, in every style; `opacity2` to a gradient's second. `center` is Apple's kind of glass, 1 is frosted.
    public let style, color, color2, direction, opacity, opacity2, center: Choice
    public let name: String
    let path: WritableKeyPath<Features, LookValues>
    /// Where the user's own two colors are stored, 0xRRGGBB.
    public let ownKeys: [String]
    public var all: [Choice] { [style, color, color2, direction, opacity, opacity2, center] }

    public static let shelf = Look("shelf", \.shelfLook), window = Look("window", \.windowLook), path = Look("path", \.pathLook)
    public static let every = [window, shelf, path]
    /// Without a color these follow light and dark mode; the shelf is always dark.
    public var followsMac: Bool { color.key != Look.shelf.color.key }
    /// Has a color, a dark shade: light words go on it.
    public var isDark: Bool { color.current != ShelfLook.none || style.current == 2 && color2.current != ShelfLook.none }

    private init(_ name: String, _ path: WritableKeyPath<Features, LookValues>) {
        self.name = name
        self.path = path
        style = Choice(key: name + "Style", title: "Style", detail: "", symbol: "square.on.square",
                       options: [("Liquid Glass", 0), ("Blur", 1), ("Gradient", 2), ("Solid", 3)], path: path.appending(path: \.style))
        color = Choice(key: name + "Color", title: "Color", detail: "", symbol: "paintpalette", options: ShelfLook.colors, path: path.appending(path: \.color))
        color2 = Choice(key: name + "Color2", title: "Second color", detail: "", symbol: "paintpalette.fill", options: ShelfLook.colors, path: path.appending(path: \.color2))
        direction = Choice(key: name + "Direction", title: "Direction", detail: "Which way the first color turns into the second.", symbol: "arrow.down.right",
                           options: [("Down", 0), ("Across", 1), ("Diagonal", 2)], path: path.appending(path: \.direction))
        func slider(_ key: String, _ value: WritableKeyPath<LookValues, Double>) -> Choice {
            Choice(key: name + key, title: "Opacity", detail: "", symbol: "circle.lefthalf.filled",
                   options: (10...100).map { ("\($0)%", Double($0) / 100) }, path: path.appending(path: value))
        }
        opacity = slider("Opacity", \.opacity)
        opacity2 = slider("Opacity2", \.opacity2)
        center = Choice(key: name + "Center", title: "Glass", detail: "", symbol: "circle.dotted", options: [("Clear", 0), ("Frosted", 1)], path: path.appending(path: \.center))
        ownKeys = [name + "OwnColor", name + "OwnColor2"]
    }
}

extension Look {
    /// What to store now for what was picked until 2.23 (`stored`: a key's old value), so it looks the same: Darkness was only part of what was drawn.
    public func carriedOver(from stored: (String) -> Double?) -> [String: Double] {
        let style = self.style.valid(stored(self.style.key)), color = self.color.valid(stored(self.color.key)), dark = stored(name + "Dark")
        let hundredths = { (v: Double) in (min(max(v, 0.1), 1) * 100).rounded() / 100 }
        var out: [String: Double] = [:]
        if let c = stored(center.key), c != 0, c != 1 { out[center.key] = c < 0.5 ? 0 : 1 }
        if style == 2 {
            let both = hundredths(stored(opacity.key) ?? 1)
            out[opacity.key] = both
            out[opacity2.key] = both
        } else if color == ShelfLook.none {
            if let dark, dark < 0.25 { out[center.key] = 0 }
        } else if ["Dark", "Color", "Opacity"].contains(where: { stored(name + $0) != nil }) {
            // More was drawn where the words are small.
            let veil = name == "shelf" ? 0 : name == "path" ? 0.65 : 0.72, black = color == ShelfLook.black, d = dark ?? 0.4
            func closed(_ d: Double) -> Double { min(1 - (1 - d - (black ? 0 : 0.12)) * (1 - (black ? veil / 2 : veil)), 1) }
            out[opacity.key] = hundredths(d < 0.4 ? closed(0.4) * d / 0.4 : closed(d))
        }
        return out
    }
}

/// A whole look to pick with one click.
public struct ReadyLook {
    public let name: String, look: LookValues
    private static let green = 0.0, ocean = 1.0, violet = 2.0, coral = 4.0  // RippleColor
    public static let all = [
        ReadyLook(name: "Clear Glass", look: LookValues(color: ShelfLook.none, center: 0)),
        ReadyLook(name: "Frosted Glass", look: LookValues(color: ShelfLook.none)),
        ReadyLook(name: "Midnight", look: LookValues(color: ShelfLook.black, opacity: 0.6)),
        ReadyLook(name: "Aurora", look: LookValues(style: 2, color: green, color2: violet, direction: 2, opacity: 0.85, opacity2: 0.75)),
        ReadyLook(name: "Sunset", look: LookValues(style: 2, color: coral, color2: violet, opacity: 0.85, opacity2: 0.85)),
        ReadyLook(name: "Deep Sea", look: LookValues(style: 2, color: ocean, color2: ShelfLook.none, opacity: 0.9)),
    ]
}

extension LookValues {
    /// The value one of `look`'s settings has here.
    public subscript(_ c: Choice, in look: Look) -> Double {
        var f = Features()
        f[keyPath: look.path] = self
        return f[keyPath: c.path]
    }
}
