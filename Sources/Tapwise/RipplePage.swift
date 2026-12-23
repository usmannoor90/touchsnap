import AppKit
import SwiftUI
import TapwiseCore

/// The ripple on the screen, the user's own way.
struct RipplePage: View {
    @AppStorage(Choice.rippleColor.key) private var color = 0.0
    @AppStorage(Choice.rippleStyle.key) private var style = 0.0
    @AppStorage("rippleOwnColor") private var own = Prefs.ownRippleColor

    var body: some View {
        PageScaffold(page: .ripple, summary: "See every tap: a ripple spreads from the pointer, in the color and animation you like.") {
            Section {
                pad
                FeatureRow(Prefs.ripple)
            }
            .onAppear { RippleGPU.prepare() }
            Section("Color") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                    ForEach(RippleColor.named + [.mixed], id: \.self) { swatch($0) }
                    ownSwatch
                }
                .padding(.vertical, 6)
            }
            Section("Animation") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(Choice.rippleStyle.options, id: \.value) { animation($0.label, $0.value) }
                }
                    .padding(.vertical, 4)
                ForEach([Choice.rippleSize, .rippleTime, .rippleWidth, .rippleStrength], id: \.key) { ChoiceRow($0) }
            }
            Section {
                HStack {
                    RowText("Reset the ripple", "Puts its color and animation back to how they came.").accessibilityElement(children: .combine)
                    Spacer()
                    Button("Reset Ripple") { Prefs.resetRipple() }
                }
            }
        }
    }

    /// A place to try it, also while it's off everywhere else.
    private var pad: some View {
        Button {
            // With the ripple on, a tap has already made one.
            let tapped = NSApp.currentEvent?.cgEvent.map(Engine.isTapwiseEvent) ?? false
            if !(features.tapRipple && tapped) { TapRipple.shared.playAtPointer() }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "hand.tap").font(.title)
                Text("Tap here to try your ripple").font(.callout.weight(.medium))
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity).frame(height: 150)
            .creamPad()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }

    private static let symbols = ["water.waves", "rainbow", "wind", "circle.circle", "drop.fill", "rays", "bubbles.and.sparkles", "sun.max.fill"]

    private func animation(_ title: String, _ value: Double) -> some View {
        let picked = Choice.rippleStyle.valid(style) == value
        return Button { Prefs.set(.rippleStyle, value) } label: {
            VStack(spacing: 7) {
                Image(systemName: Self.symbols[Int(value)]).font(.title2).frame(height: 26)
                Text(title).font(.callout.weight(picked ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(picked ? Color.white : .primary)
            .frame(maxWidth: .infinity).padding(.vertical, 11)
            .background(picked ? Theme.fill : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private func pick(_ c: RippleColor) { Prefs.set(.rippleColor, Double(c.rawValue)) }
    private func isPicked(_ c: RippleColor) -> Bool { Choice.rippleColor.valid(color) == Double(c.rawValue) }

    private func swatch(_ c: RippleColor) -> some View {
        Button { pick(c) } label: { dot(c, fill(c)) }
            .buttonStyle(PressStyle())
            .accessibilityLabel(c == .mixed ? "Mixed, a new color with every tap" : c.title)
            .accessibilityAddTraits(isPicked(c) ? .isSelected : [])
            .help(c == .mixed ? "A new color with every tap" : c.title)
    }

    /// macOS's own color picker, in the same shape as the rest.
    private var ownSwatch: some View {
        VStack(spacing: 6) {
            ColorPicker("My color", selection: Binding(get: { Color(nsColor: Theme.rgb(own)) }, set: { new in
                guard let c = NSColor(new).usingColorSpace(.sRGB) else { return }
                let byte = { (x: CGFloat) in Int((min(max(x, 0), 1) * 255).rounded()) }
                own = byte(c.redComponent) << 16 | byte(c.greenComponent) << 8 | byte(c.blueComponent)
                pick(.own)
            }), supportsOpacity: false)
            .labelsHidden()
            .padding(4)
            .overlay { Capsule().strokeBorder(Theme.green, lineWidth: 2).opacity(isPicked(.own) ? 1 : 0) }
            .frame(height: 42)
            Button { pick(.own) } label: { name(.own) }.buttonStyle(.plain)
                .accessibilityLabel("Use my color")
                .accessibilityAddTraits(isPicked(.own) ? .isSelected : [])
        }
    }

    private func fill(_ c: RippleColor) -> AnyShapeStyle {
        let shade = { (c: RippleColor, green: Int) in Color(nsColor: Theme.rgb(c.tint(green))) }
        if c == .mixed { return AnyShapeStyle(AngularGradient(colors: (RippleColor.named.prefix(7) + [.green]).map { shade($0, 0x1F9A68) }, center: .center)) }
        return AnyShapeStyle(LinearGradient(colors: [shade(c, 0x4FD39A), shade(c, 0x0B7148)], startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private func dot(_ c: RippleColor, _ fill: AnyShapeStyle) -> some View {
        VStack(spacing: 6) {
            Circle().fill(fill).frame(width: 34, height: 34)
                .overlay { Circle().strokeBorder(.white.opacity(0.35)) }
                .overlay { if isPicked(c) { Image(systemName: "checkmark").font(.callout.bold()).foregroundStyle(.white).shadow(radius: 1) } }
                .padding(4)
                .overlay { Circle().strokeBorder(Theme.green, lineWidth: 2).opacity(isPicked(c) ? 1 : 0) }
            name(c)
        }
        .contentShape(Rectangle())
    }

    private func name(_ c: RippleColor) -> some View {
        Text(c.title).font(.callout.weight(isPicked(c) ? .semibold : .regular)).foregroundStyle(isPicked(c) ? Color.primary : Theme.quiet)
    }
}
