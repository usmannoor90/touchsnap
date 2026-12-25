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
    public static let shelfStyle = Choice(
        key: "shelfStyle", title: "Style", detail: "", symbol: "square.on.square",
        options: [("Liquid Glass", 0), ("Blur", 1), ("Gradient", 2), ("Solid", 3)], path: \.shelfStyle)
    public static let shelfColor = Choice(
        key: "shelfColor", title: "Color", detail: "", symbol: "paintpalette", options: ShelfLook.colors, path: \.shelfColor)
    public static let shelfColor2 = Choice(
        key: "shelfColor2", title: "Second color", detail: "", symbol: "paintpalette.fill", options: ShelfLook.colors, path: \.shelfColor2)
    public static let shelfDirection = Choice(
        key: "shelfDirection", title: "Direction", detail: "Which way the first color turns into the second.", symbol: "arrow.down.right",
        options: [("Down", 0), ("Across", 1), ("Diagonal", 2)], path: \.shelfDirection)
    public static let shelfDark = Choice(
        key: "shelfDark", title: "Darkness", detail: "Darker hides more of what is behind, so names are easier to read.", symbol: "circle.lefthalf.filled",
        options: [("Normal", 0.4), ("Dark", 0.6), ("Very dark", 0.8)], path: \.shelfDark)
    /// Only for Liquid Glass without a color: how much of the blur is behind the words.
    public static let shelfCenter = Choice(
        key: "shelfCenter", title: "Center", detail: "How much the glass hides behind the words. Over a busy page, names are easier to read with more.", symbol: "circle.dotted",
        options: [("Clear", 0), ("Light", 0.35), ("Soft", 0.7), ("Frosted", 1)], path: \.shelfCenter)
    public static let shelfLook = [shelfStyle, shelfColor, shelfColor2, shelfDirection, shelfDark, shelfCenter]
    public static let all = [doubleTap, typing, dragTiming, keepDragKey, shelfPlace] + shelfLook + ripple

    private static func flag(_ f: CGEventFlags) -> Double { Double(f.rawValue) }
}
