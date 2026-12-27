import AppKit

/// How TouchSnap's own icons look in Finder's right-click menu. Apps keep their own icons.
public struct RCIconLook: Codable, Equatable {
    public enum Style: String, Codable, CaseIterable {
        /// `symbol`: just the lines, no background.
        case symbol, tile, circle, none
        public var title: String {
            switch self {
            case .symbol: return "Lines"
            case .tile: return "Tile"
            case .circle: return "Circle"
            case .none: return "No icons"
            }
        }
    }
    /// How thick the lines are in the `symbol` style.
    public enum Lines: String, Codable, CaseIterable {
        case thin, regular, bold
        public var title: String { rawValue.capitalized }
        var weight: NSFont.Weight { self == .thin ? .light : self == .regular ? .medium : .heavy }
    }
    public var style = Style.symbol
    public var lines = Lines.regular
    /// 0xRRGGBB for every icon; nil: like the menu's own text, dark or light with it.
    public var color: Int?
    /// Each icon in a color of its own; `color` is not used.
    public var colorful = false
    /// The user's color for one item (by RCAction), before all of the above.
    public var items: [String: Int] = [:]

    public init() {}

    /// Files from older or newer versions: keep what is understood, default the rest.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        style = (try? c.decodeIfPresent(Style.self, forKey: .style)) ?? .symbol
        lines = (try? c.decodeIfPresent(Lines.self, forKey: .lines)) ?? .regular
        color = (try? c.decodeIfPresent(Int.self, forKey: .color)) ?? nil
        colorful = (try? c.decodeIfPresent(Bool.self, forKey: .colorful)) ?? false
        items = (try? c.decodeIfPresent([String: Int].self, forKey: .items)) ?? [:]
    }

    /// One of the named colors, at a shade that shows on both light and dark menus.
    public static func named(_ c: RippleColor) -> Int { c.tint(0x1A8F60) }

    private static let wheel: [RippleColor] = [.ocean, .coral, .violet, .green, .rose, .gold, .lime, .frost]

    /// The color of an item's icon; `type` counts the kinds inside New File.
    public func color(for a: RCAction, type: Int? = nil) -> Int? {
        if let own = items[a.rawValue] { return own }
        guard colorful else { return color }
        return Self.named(Self.wheel[(type ?? RCAction.allCases.firstIndex(of: a)!) % Self.wheel.count])
    }

    /// A named color is brighter as a bare symbol on a dark menu; the user's own is shown as picked.
    func shown(_ hex: Int?, dark: Bool) -> Int? {
        guard dark, style == .symbol, let c = RippleColor.named.first(where: { Self.named($0) == hex }) else { return hex }
        return c.tint(0x45C78F)
    }

    /// Whether menus are dark right now.
    public static var darkMenus: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }

    /// The finished icon, or nil without icons.
    public func icon(_ symbol: String, for a: RCAction, type: Int? = nil, dark: Bool = RCIconLook.darkMenus) -> NSImage? {
        guard style != .none else { return nil }
        return rcIcon(symbol, style, shown(color(for: a, type: type), dark: dark), dark: dark, lines: lines)
    }
}

private(set) var drawnIcons: [String: NSImage] = [:]

/// A menu icon, the size of the app icons beside it. A finished picture, not a template: Finder copies menu
/// items across processes and loses that flag, which drew plain symbols black on a dark menu.
func rcIcon(_ symbol: String, _ style: RCIconLook.Style, _ color: Int?, dark: Bool, lines: RCIconLook.Lines = .regular) -> NSImage {
    let key = "\(symbol) \(style) \(color ?? -1) \(dark) \(lines)"
    if let i = drawnIcons[key] { return i }
    let rgb = { (hex: Int) in NSColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1) }
    let side = iconSide
    let image = rcPicture(64) {  // sharp on every screen
        var ink = rgb(color ?? (dark ? 0xEBEBEB : 0x262626)), room = 15.0
        if style != .symbol {
            let back = color ?? 0x6E7370, r = style == .circle ? side / 2 - 0.5 : 3.5
            rgb(back).setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: side, height: side).insetBy(dx: style == .circle ? 0.5 : 1, dy: style == .circle ? 0.5 : 1), xRadius: r, yRadius: r).fill()
            ink = OKLCH(back).l > 0.75 ? rgb(0x1C1C1C) : .white  // readable on a pale color too
            room = style == .circle ? 10 : 11
        }
        let look = NSImage.SymbolConfiguration(pointSize: style == .symbol ? 13 : 9, weight: style == .symbol ? lines.weight : .semibold)
            .applying(.init(paletteColors: [ink]))
        if let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(look) {
            let fit = min(1, room / max(glyph.size.width, glyph.size.height))
            let w = glyph.size.width * fit, h = glyph.size.height * fit
            glyph.draw(in: NSRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
    }
    if drawnIcons.count >= 200 { drawnIcons = [:] }  // dragging in the color picker passes hundreds of colors
    drawnIcons[key] = image
    return image
}

private let iconSide = 16.0

/// What `draw` draws, as a picture at menu size, once for each number of `pixels`.
func rcPicture(_ pixels: Int..., draw: () -> Void) -> NSImage {
    let image = NSImage(size: NSSize(width: iconSide, height: iconSide))
    for p in pixels {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: p, pixelsHigh: p, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        image.addRepresentation(rep)
    }
    return image
}
