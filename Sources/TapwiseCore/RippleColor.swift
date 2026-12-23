import Foundation

/// The ripple's color (Choice.rippleColor). The ripple is drawn in shades of TouchSnap's green; each other
/// color is those shades turned around the color wheel at the same lightness, so it keeps its depth.
public enum RippleColor: Int, CaseIterable {
    case green, ocean, violet, rose, coral, gold, lime, frost
    case mixed  // a new one with every tap
    case own    // the user's, from the color picker

    public static let named: [RippleColor] = [.green, .ocean, .violet, .rose, .coral, .gold, .lime, .frost]

    public var title: String {
        switch self {
        case .green: return "Green"
        case .ocean: return "Ocean"
        case .violet: return "Violet"
        case .rose: return "Rose"
        case .coral: return "Coral"
        case .gold: return "Gold"
        case .lime: return "Lime"
        case .frost: return "Frost"
        case .mixed: return "Mixed"
        case .own: return "My color"
        }
    }

    /// The green shade `green` (0xRRGGBB) in this color. `own` is the user's color, for .own.
    public func tint(_ green: Int, own: Int = 0) -> Int {
        let turn: (hue: Double, chroma: Double)  // degrees from green, and how much more colorful
        switch self {
        case .green, .mixed: return green
        case .ocean: turn = (92, 1.25)
        case .violet: turn = (135, 1.35)
        case .rose: turn = (200, 1.4)
        case .coral: turn = (-122, 1.3)
        case .gold: turn = (-74, 1.2)
        case .lime: turn = (-34, 1.3)
        case .frost: turn = (92, 0.12)
        case .own:
            let mine = OKLCH(own), base = OKLCH(0x0B7148)
            turn = ((mine.h - base.h) * 180 / .pi, min(mine.c / base.c, 2))
        }
        return OKLCH(green).turned(turn.hue, chroma: turn.chroma)
    }
}

/// Lightness, colorfulness and hue as people see them (Björn Ottosson's Oklab).
struct OKLCH {
    let l: Double, c: Double, h: Double

    init(_ hex: Int) {
        let v = [16, 8, 0].map { shift -> Double in
            let x = Double(hex >> shift & 255) / 255
            return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        let a = cbrt(0.4122214708 * v[0] + 0.5363325363 * v[1] + 0.0514459929 * v[2])
        let b = cbrt(0.2119034982 * v[0] + 0.6806995451 * v[1] + 0.1073969566 * v[2])
        let d = cbrt(0.0883024619 * v[0] + 0.2817188376 * v[1] + 0.6299787005 * v[2])
        l = 0.2104542553 * a + 0.793617785 * b - 0.0040720468 * d
        let x = 1.9779984951 * a - 2.428592205 * b + 0.4505937099 * d, y = 0.0259040371 * a + 0.7827717662 * b - 0.808675766 * d
        c = hypot(x, y)
        h = atan2(y, x)
    }

    /// As 0xRRGGBB, with as much color as a screen can show at this lightness.
    func turned(_ degrees: Double, chroma: Double) -> Int {
        let hue = h + degrees * .pi / 180
        func light(_ c: Double) -> [Double] {
            let x = c * cos(hue), y = c * sin(hue)
            let a = pow(l + 0.3963377774 * x + 0.2158037573 * y, 3), b = pow(l - 0.1055613458 * x - 0.0638541728 * y, 3)
            let d = pow(l - 0.0894841775 * x - 1.291485548 * y, 3)
            return [4.0767416621 * a - 3.3077115913 * b + 0.2309699292 * d,
                    -1.2684380046 * a + 2.6097574011 * b - 0.3413193965 * d,
                    -0.0041960863 * a - 0.7034186147 * b + 1.707614701 * d]
        }
        var c = self.c * chroma
        while c > 0, !light(c).allSatisfy({ (-0.0001...1.0001).contains($0) }) { c -= 0.002 }
        return light(max(c, 0)).reduce(0) { hex, v in
            let v = min(max(v, 0), 1), s = v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
            return hex << 8 | Int((s * 255).rounded())
        }
    }
}
