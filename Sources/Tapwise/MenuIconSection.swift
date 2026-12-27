import SwiftUI
import TapwiseCore

/// The icons in Finder's menu, the user's own way: their style, one color for all, and a color for each item.
struct MenuIconSection: View {
    @Binding var look: RCIconLook
    @Environment(\.colorScheme) private var scheme  // redraws the icons when the Mac turns dark or light

    private static let named = RippleColor.named
    private static let items = RCAction.builtIns + [.openIn]

    var body: some View {
        Section {
            HStack(spacing: 8) { ForEach(RCIconLook.Style.allCases, id: \.self, content: style) }
                .padding(.vertical, 4)
            if look.style == .symbol {
                Picker("Line thickness", selection: $look.lines) { ForEach(RCIconLook.Lines.allCases, id: \.self) { Text($0.title) } }
                    .pickerStyle(.segmented)
            }
            if look.style != .none {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 12) {
                    Swatch(title: "Match menu", fill: AnyShapeStyle(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)),
                           picked: !look.colorful && look.color == nil, help: "Dark or light, like the menu\u{2019}s own text") { set(nil) }
                    Swatch(title: "Colorful", fill: AnyShapeStyle(AngularGradient(colors: (Self.named.prefix(7) + [.green]).map { Self.shade(RCIconLook.named($0)) }, center: .center)),
                           picked: look.colorful, help: "A different color for each item") { look.colorful = true }
                    Swatch(title: "White", fill: AnyShapeStyle(.white), picked: isPicked(0xFFFFFF), help: "Best on dark menus", check: .black) { set(0xFFFFFF) }
                    Swatch(title: "Black", fill: AnyShapeStyle(.black), picked: isPicked(0), help: "Best on light menus") { set(0) }
                    ForEach(Self.named, id: \.self) { c in
                        let hex = RCIconLook.named(c)
                        Swatch(title: c.title, fill: AnyShapeStyle(Self.shade(hex)), picked: isPicked(hex)) { set(hex) }
                    }
                    OwnSwatch(hex: Binding(get: { own }, set: { set($0) }), picked: ownPicked) { set(own) }
                }
                .padding(.vertical, 6)
                DisclosureGroup("A color for each item") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible())], spacing: 8) { ForEach(Self.items, id: \.self, content: item) }
                        .padding(.vertical, 6)
                }
            }
        } header: {
            Text("Menu icons")
        } footer: {
            Text("Changes show the next time you right-click in Finder. Apps keep their own icons.")
                .font(.callout).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func shade(_ hex: Int) -> Color { Color(nsColor: Theme.rgb(hex)) }

    /// The picker's color: the one in use, else the last one of the user's own.
    static let ownKey = "menuIconOwnColor"
    @AppStorage(ownKey) private var lastOwn = 0x3D7BFF
    private var own: Int { ownPicked ? look.color! : lastOwn }
    private var ownPicked: Bool { !look.colorful && look.color.map { hex in hex != 0 && hex != 0xFFFFFF && !Self.named.contains { RCIconLook.named($0) == hex } } ?? false }

    private func isPicked(_ hex: Int) -> Bool { !look.colorful && look.color == hex }

    private func set(_ hex: Int?) {
        var new = look  // one change, so it is saved once
        new.colorful = false
        new.color = hex
        look = new
        if ownPicked { lastOwn = look.color! }
    }

    private func style(_ s: RCIconLook.Style) -> some View {
        let picked = look.style == s
        var sample = look
        sample.style = s
        return Button { look.style = s } label: {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    ForEach([RCAction.newFile, .copyPath, .hiddenFiles], id: \.self) { a in
                        if let i = sample.icon(a.symbol, for: a, dark: scheme == .dark) { Image(nsImage: i).resizable().frame(width: 20, height: 20) }
                    }
                    if s == .none { Image(systemName: "text.alignleft").font(.title3).foregroundStyle(Theme.quiet) }
                }
                .frame(height: 24)
                Text(s.title).font(.callout.weight(picked ? .semibold : .regular))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(Color.primary.opacity(picked ? 0.1 : 0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.green, lineWidth: 2).opacity(picked ? 1 : 0) }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(s.title)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private func item(_ a: RCAction) -> some View {
        HStack(spacing: 8) {
            if let i = look.icon(a.symbol, for: a, dark: scheme == .dark) { Image(nsImage: i).resizable().frame(width: 18, height: 18) }
            Text(a.title).lineLimit(1)
            Spacer(minLength: 4)
            if look.items[a.rawValue] != nil {
                Button { look.items[a.rawValue] = nil } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.borderless).help("Use the color above again").accessibilityLabel("Use the shared color for \(a.title)")
            }
            HexPicker(title: "Color of \(a.title)", hex: Binding(get: { look.color(for: a) ?? 0x8E8E93 }, set: { look.items[a.rawValue] = $0 }))
        }
    }
}
