import AppKit
import SwiftUI

/// TouchSnap's look, from its icon: green, cream, glass on the controls. See DESIGN.md.
enum Theme {
    /// Icons, switches and "done" marks.
    static let green = Color(nsColor: nsGreen)
    static let nsGreen = dynamic(0x1F6B49, 0x4DB283)
    /// Behind white text.
    static let fill = Color(nsColor: dynamic(0x1F6B49, 0x2D7352))
    /// Needs you.
    static let amber = Color(nsColor: dynamic(0x9A4B00, 0xFFB35C))
    static let page = Color(nsColor: dynamic(0xFBF8F1, 0x131A16))
    /// Behind text on glass: nearly solid, so it reads over any window.
    static let tile = Color(nsColor: dynamic(0xFFFFFF, 0x24302A)).opacity(0.8)
    /// The trackpad and what is drawn on it, the same in light and dark, like the icon.
    static let cream = Color(nsColor: rgb(0xF3EBD6)), sand = Color(nsColor: rgb(0xE0D4B4))
    static let ink = Color(nsColor: rgb(0x0D2E20)), leaf = Color(nsColor: rgb(0x2D7352))
    /// On the black pill: cut and waiting (like the Finder badge), and done.
    static let pending = Color(nsColor: rgb(0xFFB35C))
    static let mint = Color(nsColor: rgb(0x7FD6AC))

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

/// The icon's green, with a tap's rings spreading out.
struct TapBackdrop: View {
    var body: some View {
        LinearGradient(colors: [Color(nsColor: Theme.rgb(0x2F7D59)), Color(nsColor: Theme.rgb(0x0B3324))], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Canvas { g, size in
                    let c = CGPoint(x: size.width * 0.78, y: size.height * 0.2)
                    for i in 1...6 {
                        let r = Double(i) * size.height * 0.26
                        g.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                                 with: .color(Theme.cream.opacity(0.42 - Double(i) * 0.055)), lineWidth: size.height * 0.034)
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

extension View {
    /// Liquid Glass from macOS 26, the older frosted material before it.
    @ViewBuilder func glassPanel(_ radius: CGFloat) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: .rect(cornerRadius: radius))
        } else {
            background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius))
        }
    }

    @ViewBuilder func glassButtons() -> some View {
        if #available(macOS 26.0, *) { buttonStyle(ClearGlassButton()) } else { buttonStyle(.bordered) }
    }

    /// The one main action on a page.
    @ViewBuilder func mainButton() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glassProminent).tint(Theme.fill)
        } else {
            buttonStyle(.borderedProminent).tint(Theme.fill)
        }
    }

    /// The cream trackpad surface under demos.
    func creamPad(_ radius: CGFloat = 12) -> some View {
        background(LinearGradient(colors: [Theme.cream, Theme.sand], startPoint: .top, endPoint: .bottom),
                   in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.ink.opacity(0.12)))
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
            Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
