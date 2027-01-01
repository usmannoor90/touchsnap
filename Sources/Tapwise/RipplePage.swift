import AppKit
import SwiftUI
import TapwiseCore

/// The ripple on the screen, the user's own way.
struct RipplePage: View {
    @AppStorage(Choice.rippleColor.key) private var color = 0.0
    @AppStorage(Choice.rippleStyle.key) private var style = 0.0
    @AppStorage(Prefs.ownRippleKey) private var own = Prefs.ownRippleStandard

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
            Label("Tap here to try your ripple", systemImage: "hand.tap").font(.body.weight(.medium)).foregroundStyle(Theme.text)
                .padding(.horizontal, 16).padding(.vertical, 9).background(.white, in: Capsule())
                .frame(maxWidth: .infinity).frame(height: 170)
                .background { Wallpaper() }.clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }

    private static let symbols = ["water.waves", "camera.filters", "wind", "circle.circle", "drop.fill", "rays", "bubbles.and.sparkles", "sun.max.fill"]

    private func animation(_ title: String, _ value: Double) -> some View {
        let picked = Choice.rippleStyle.valid(style) == value
        return PictureTile(title: title, picked: picked, action: { Prefs.set(.rippleStyle, value) }) {
            Image(systemName: Self.symbols[Int(value)]).font(.title2).frame(height: 26)
        }
    }

    private func pick(_ c: RippleColor) { Prefs.set(.rippleColor, Double(c.rawValue)) }
    private func isPicked(_ c: RippleColor) -> Bool { Choice.rippleColor.valid(color) == Double(c.rawValue) }

    private func swatch(_ c: RippleColor) -> some View {
        Swatch(title: c.title, fill: swatchFill(c), picked: isPicked(c), help: c == .mixed ? "A new color with every tap" : c.title) { pick(c) }
    }

    private var ownSwatch: some View {
        OwnSwatch(hex: Binding(get: { own }, set: { own = $0; pick(.own) }), picked: isPicked(.own)) { pick(.own) }
    }

}

func swatchFill(_ c: RippleColor) -> AnyShapeStyle {
    let shade = { (c: RippleColor, green: Int) in Color(nsColor: Theme.rgb(c.tint(green))) }
    if c == .mixed { return AnyShapeStyle(AngularGradient(colors: (RippleColor.named.prefix(7) + [.green]).map { shade($0, 0x1F9A68) }, center: .center)) }
    return AnyShapeStyle(LinearGradient(colors: [shade(c, 0x4FD39A), shade(c, 0x0B7148)], startPoint: .topLeading, endPoint: .bottomTrailing))
}

/// One thing to pick: a picture with its name.
struct PictureTile<Picture: View>: View {
    let title: String, picked: Bool, action: () -> Void
    @ViewBuilder let picture: Picture

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                picture
                Text(title).font(.callout.weight(picked ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(picked ? Theme.page : .primary)
            .frame(maxWidth: .infinity).padding(.vertical, 13)
            .background(Color.primary.opacity(picked ? 0.92 : 0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .moves(with: picked)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// One color to pick: a dot with its name.
struct Swatch: View {
    let title: String
    let fill: AnyShapeStyle
    let picked: Bool
    var help: String?
    var check = Color.white
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            VStack(spacing: 6) {
                Circle().fill(fill).frame(width: 34, height: 34)
                    .overlay { Circle().strokeBorder(check == .white ? Color.white.opacity(0.35) : .primary.opacity(0.2)) }
                    .overlay { Image(systemName: "checkmark").font(.callout.bold()).foregroundStyle(check).shadow(radius: check == .white ? 1 : 0).scaleEffect(picked ? 1 : 0.4).opacity(picked ? 1 : 0) }
                    .padding(4)
                    .overlay { Circle().strokeBorder(.primary, lineWidth: 2).scaleEffect(picked ? 1 : 0.8).opacity(picked ? 1 : 0) }
                SwatchName(title: title, picked: picked)
            }
            .moves(with: picked)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(help.map { $0 == title ? title : "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .help(help ?? title)
    }
}

/// macOS's own color picker, in the same shape as the rest.
struct OwnSwatch: View {
    let hex: Binding<Int>
    let picked: Bool
    let use: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HexPicker(title: "My color", hex: hex)
                .padding(4)
                .overlay { Capsule().strokeBorder(.primary, lineWidth: 2).opacity(picked ? 1 : 0) }
                .frame(height: 42)
            Button(action: use) { SwatchName(title: "My color", picked: picked) }.buttonStyle(.plain)
                .accessibilityLabel("Use my color")
                .accessibilityAddTraits(picked ? .isSelected : [])
        }
        .moves(with: picked)
    }
}

/// macOS's color picker for a 0xRRGGBB color.
struct HexPicker: View {
    let title: String
    let hex: Binding<Int>

    var body: some View {
        ColorPicker(title, selection: Binding(get: { Color(nsColor: Theme.rgb(hex.wrappedValue)) }, set: { new in
            guard let c = NSColor(new).usingColorSpace(.sRGB) else { return }
            let byte = { (x: CGFloat) in Int((min(max(x, 0), 1) * 255).rounded()) }
            hex.wrappedValue = byte(c.redComponent) << 16 | byte(c.greenComponent) << 8 | byte(c.blueComponent)
        }), supportsOpacity: false)
        .labelsHidden()
    }
}

private struct SwatchName: View {
    let title: String
    let picked: Bool
    var body: some View {
        Text(title).font(.callout.weight(picked ? .semibold : .regular)).foregroundStyle(picked ? Color.primary : Theme.quiet)
    }
}
