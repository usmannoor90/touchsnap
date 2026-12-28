import AppKit
import SwiftUI
import TapwiseCore

/// A whole look as it can be kept or given to another Look: the settings by name ("Style", "Color"…) and the user's own two colors.
struct LookPick: Codable, Equatable {
    var values: [String: Double], own: [Int]

    init(values: [String: Double], own: [Int]) { self.values = values; self.own = own }
    init(_ look: Look) {
        values = Dictionary(uniqueKeysWithValues: look.all.map { (Self.part($0, look), $0.valid(UserDefaults.standard.object(forKey: $0.key) as? Double)) })
        own = zip(look.ownKeys, Prefs.ownLookColors).map { UserDefaults.standard.object(forKey: $0) as? Int ?? $1 }
    }
    init(_ ready: ReadyLook) {
        values = Dictionary(uniqueKeysWithValues: Look.window.all.map { (Self.part($0, .window), ready.look[$0, in: .window]) })
        own = Prefs.ownLookColors
    }

    private static func part(_ c: Choice, _ look: Look) -> String { String(c.key.dropFirst(look.name.count)) }
    subscript(_ name: String) -> Double { values[name] ?? 0 }

    /// Only what can be seen: a second color counts in a gradient, an opacity where there is a color, and so on.
    var seen: LookPick {
        var p = self
        let gradient = self["Style"] == 2, none = (self["Color"] == ShelfLook.none, self["Color2"] == ShelfLook.none), mine = Double(RippleColor.own.rawValue)
        if !gradient { for key in ["Color2", "Opacity2", "Direction"] { p.values[key] = nil } }
        if none.0 || self["Style"] == 3 { p.values["Opacity"] = nil }
        if none.1 { p.values["Opacity2"] = nil }
        if self["Style"] != 0 { p.values["Center"] = nil }
        p.own = [self["Color"] == mine ? own[0] : -1, gradient && self["Color2"] == mine ? own[1] : -1]
        return p
    }

    /// The user's own colors stay when this look doesn't use them. `all`: those too, to put a look back as it was.
    func use(for look: Look, all: Bool = false) {
        for c in look.all { if let v = values[Self.part(c, look)] { Prefs.set(c, c.valid(v)) } }
        for (key, hex) in zip(look.ownKeys, all ? own : seen.own) where hex >= 0 { UserDefaults.standard.set(hex, forKey: key) }
    }
}

/// How the TouchSnap window looks. The window itself shows each change too.
struct AppearancePage: View {
    var body: some View {
        PageScaffold(page: .appearance, summary: "How this window looks. Pick something, and the window changes at once.") {
            LookSections(look: .window, name: "window", standard: "Frosted Glass") { WindowPreview() }
        }
    }
}

/// The window, small. Only to look at.
private struct WindowPreview: View {
    private let look = LookStyle(.window, plain: Theme.page)

    var body: some View {
        let panel = RoundedRectangle(cornerRadius: 11, style: .continuous)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) { ForEach([0xFF5F57, 0xFEBC2E, 0x28C840], id: \.self) { Circle().fill(Color(nsColor: Theme.rgb($0))).frame(width: 9, height: 9) } }
            HStack(spacing: 9) {
                VStack(alignment: .leading, spacing: 7) { ForEach([SettingsPage.general, .tapping, .shelf, .appearance]) { Label($0.rawValue, systemImage: $0.symbol).font(.caption) } }
                    .padding(10).frame(width: 118, alignment: .leading).frame(maxHeight: .infinity, alignment: .top).background { panel.stroke(.primary.opacity(0.16)) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(SettingsPage.appearance.rawValue).font(.headline)
                    Text("Pick something, and the window changes at once.").font(.caption)
                }
                .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background { panel.stroke(.primary.opacity(0.16)) }
            }
        }
        .shadow(color: look.plain.opacity(look.clear ? 0.9 : 0), radius: 1.5).shadow(color: look.plain.opacity(look.clear ? 0.9 : 0), radius: 5)
        .padding(12).frame(width: 400, height: 168)
        .background { LookGlass(look: look, shape: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
        .environment(\.colorScheme, look.dark || macIsDark ? .dark : .light)
        .lookPreview("How the window looks now")
    }
}

/// The Mac's own mode, also when the window has a dark color.
var macIsDark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

extension View {
    /// Shows this over something colorful, so the glass shows. Only to look at.
    func lookPreview(_ label: String) -> some View {
        environment(\.colorScheme, .dark)
            .padding(.vertical, 16).frame(maxWidth: .infinity, minHeight: 200)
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

/// Everything a Look can be, the same on every page, with a live one on top.
struct LookSections<Preview: View>: View {
    let name: String, standard: String
    let look: LookStyle
    @ViewBuilder let preview: Preview
    @StateObject private var before = Box<(used: LookPick, all: [(Look, LookPick)])?>(nil)

    init(look: Look, name: String, standard: String, @ViewBuilder preview: () -> Preview) {
        self.name = name
        self.standard = standard
        self.look = LookStyle(look)
        self.preview = preview()
    }

    var body: some View {
        let l = look.look, style = look.style, now = LookPick(l)
        let _ = (look.kind, look.opacity, look.opacity2)  // `now` reads the settings itself: this draws the ring anew when one changes
        Section {
            preview
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
                ForEach(ReadyLook.all, id: \.name) { r in
                    let pick = LookPick(r)
                    LookTile(name: r.name, pick: pick, picked: pick.seen == now.seen) { pick.use(for: l) }
                }
            }
            .padding(.vertical, 4)
        } header: { if l.name != Look.window.name { Text("How it looks") } }  // else the page's own title says it
        Section("Make your own") {
            HStack(spacing: 8) {
                ForEach(l.style.options, id: \.value) { o in
                    PictureTile(title: o.label, picked: style == Int(o.value), action: { pickStyle(o.value) }) {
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
            if style == 0, !look.noGlass, !look.solid {
                Segments(choice: l.center, title: "Glass", detail: look.frosted ? "Soft behind the words, so they are easy to read." : "Shows everything behind it. Over a busy page, words are harder to read.")
            }
            if style == 2 {
                VStack(alignment: .leading, spacing: 10) {
                    GradientBar(look: look)
                    Segments(choice: l.direction, title: "Direction", detail: "Which way the first color turns into the second.", symbols: ["arrow.down", "arrow.right", "arrow.down.right"])
                }
                .padding(.vertical, 4)
            }
        }
        Section(style == 2 ? "First color" : "Color") { LookColors(color: l.color, opacity: style == 3 || look.noGlass || look.solid ? nil : l.opacity, ownKey: l.ownKeys[0], own: Prefs.ownLookColors[0]) }
        if style == 2 { Section("Second color") { LookColors(color: l.color2, opacity: look.noGlass || look.solid ? nil : l.opacity2, ownKey: l.ownKeys[1], own: Prefs.ownLookColors[1]) } }
        Section {
            HStack {
                let done = before.value?.used == now
                RowText("Use this look everywhere", done ? "Done. They all look the same now." : "Also for \(others).").accessibilityElement(children: .combine)
                Spacer()
                if done { Button("Undo") { before.value?.all.forEach { $1.use(for: $0, all: true) }; before.value = nil } }
                else { Button("Use Everywhere") { before.value = (now, Look.every.map { ($0, LookPick($0)) }); Look.every.forEach { now.use(for: $0) } } }
            }
            HStack {
                RowText("Reset the look", "Puts the \(name) back to \(standard).").accessibilityElement(children: .combine)
                Spacer()
                Button("Reset Look") { Prefs.reset(l) }
            }
        }
    }

    private var others: String {
        Look.every.filter { $0.name != look.look.name }.map { ["window": "this window", "shelf": "the shelf", "path": "the Go to Path box"][$0.name]! }.formatted(.list(type: .and).locale(Locale(identifier: "en")))
    }

    private func pickStyle(_ style: Double) {
        let l = look.look
        if style == 2, look.color == ShelfLook.none, look.color2 == ShelfLook.none {  // a gradient of nothing
            Prefs.set(l.color, Double(RippleColor.green.rawValue))
            Prefs.set(l.color2, Double(RippleColor.violet.rawValue))
        }
        withAnimation(Theme.motion(reduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) { Prefs.set(l.style, style) }  // rows come and go
    }

    private func note(_ text: String) -> some View { Text(text).font(.callout).foregroundStyle(Theme.quiet) }
}

/// A look to pick: a small card of it on the blue desktop, with its name.
struct LookTile: View {
    let name: String, pick: LookPick, picked: Bool
    var help: String?
    let use: () -> Void

    var body: some View {
        Button(action: use) {
            VStack(spacing: 6) {
                LookPicture(pick: pick).frame(height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(3).overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.primary, lineWidth: 2).scaleEffect(picked ? 1 : 0.94).opacity(picked ? 1 : 0) }
                Text(name).font(.callout.weight(picked ? .semibold : .regular)).foregroundStyle(picked ? Color.primary : Theme.quiet).lineLimit(1).minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
            .moves(with: picked)
        }
        .buttonStyle(PressStyle())
        .help(help ?? name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// Drawn, not real glass: a dozen of those would be slow.
struct LookPicture: View {
    let pick: LookPick

    var body: some View {
        let card = RoundedRectangle(cornerRadius: 7, style: .continuous), style = pick["Style"]
        Wallpaper().overlay {
            Group {
                if style == 2 { card.fill(LinearGradient(colors: ends, startPoint: [.top, .leading, .topLeading][Int(pick["Direction"])], endPoint: [.bottom, .trailing, .bottomTrailing][Int(pick["Direction"])])) }
                else if let color = shade("Color", 0, deep: true) { card.fill(color.opacity(style == 3 ? 1 : pick["Opacity"])) }
                else if style == 3 { card.fill(Theme.page) }
                else if style == 0, pick["Center"] == 0 { card.fill(.white.opacity(0.14)) }
                else { card.fill(.white.opacity(0.45)) }
            }
            .overlay { card.strokeBorder(.white.opacity(style == 0 ? 0.8 : 0.25)) }
            .padding(9)
        }
    }

    private var ends: [Color] {
        let a = shade("Color", 0, deep: false), b = shade("Color2", 1, deep: false)
        return [a?.opacity(pick["Opacity"]) ?? b?.opacity(0) ?? .clear, b?.opacity(pick["Opacity2"]) ?? a?.opacity(0) ?? .clear]
    }
    private func shade(_ name: String, _ i: Int, deep: Bool) -> Color? {
        pick[name] == ShelfLook.none ? nil : Color(nsColor: Theme.rgb(ShelfLook.shade(pick[name], own: pick.own[i], deep: deep)))
    }
}

/// The two colors and how they mix; squares show through where they are thin.
private struct GradientBar: View {
    let look: LookStyle

    var body: some View {
        let bar = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Canvas { g, size in
            for x in 0..<Int(size.width / 8 + 1) { for y in 0..<Int(size.height / 8 + 1) {
                g.fill(Path(CGRect(x: x * 8, y: y * 8, width: 8, height: 8)), with: .color(Color(white: (x + y) % 2 == 0 ? 0.85 : 0.6)))
            } }
        }
        .overlay(Rectangle().fill(look.gradient(from: .leading, to: .trailing)))
        .frame(height: 30).clipShape(bar).overlay(bar.strokeBorder(.primary.opacity(0.15)))
        .accessibilityHidden(true)
    }
}

/// A few values side by side: all of them show at once.
private struct Segments: View {
    let choice: Choice, title: String, detail: String
    var symbols: [String] = []
    @AppStorage private var value: Double

    init(choice: Choice, title: String, detail: String, symbols: [String] = []) {
        self.choice = choice
        self.title = title
        self.detail = detail
        self.symbols = symbols
        _value = AppStorage(wrappedValue: choice.standard, choice.key)
    }

    var body: some View {
        HStack(spacing: 14) {
            RowText(title, detail)
            Spacer(minLength: 0)
            Picker(title, selection: Binding(get: { choice.valid(value) }, set: { Prefs.set(choice, $0) })) {
                ForEach(Array(choice.options.enumerated()), id: \.element.value) { i, o in
                    if symbols.isEmpty { Text(o.label).tag(o.value) } else { Image(systemName: symbols[i]).help(o.label).accessibilityLabel(o.label).tag(o.value) }
                }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        }
    }
}

/// The colors, and right under them how much of the picked one there is. No color: nothing to make thinner.
private struct LookColors: View {
    let choice: Choice, opacity: Choice?
    @AppStorage private var color: Double
    @AppStorage private var own: Int

    init(color: Choice, opacity: Choice?, ownKey: String, own: Int) {
        choice = color
        self.opacity = opacity
        _color = AppStorage(wrappedValue: color.standard, color.key)
        _own = AppStorage(wrappedValue: own, ownKey)
    }

    var body: some View {
        let mine = Double(RippleColor.own.rawValue), picked = choice.valid(color)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
            ForEach(choice.options.filter { $0.value != mine }, id: \.value) { o in
                if o.value == ShelfLook.none {
                    Swatch(title: o.label, fill: AnyShapeStyle(.clear), picked: picked == o.value, check: .primary) { Prefs.set(choice, o.value) }
                        .overlay(alignment: .top) { if picked != o.value { Image(systemName: "line.diagonal").font(.system(size: 22, weight: .light)).foregroundStyle(Theme.quiet).frame(height: 42).allowsHitTesting(false) } }
                } else {
                    Swatch(title: o.label, fill: RippleColor(rawValue: Int(o.value)).map(swatchFill) ?? AnyShapeStyle(.black), picked: picked == o.value) { Prefs.set(choice, o.value) }
                }
            }
            OwnSwatch(hex: Binding(get: { own }, set: { own = $0; Prefs.set(choice, mine) }), picked: picked == mine) { Prefs.set(choice, mine) }
        }
        .padding(.vertical, 6)
        if let opacity, picked != ShelfLook.none { OpacityRow(opacity) }
    }
}

private struct OpacityRow: View {
    let choice: Choice
    @AppStorage private var value: Double

    init(_ choice: Choice) {
        self.choice = choice
        _value = AppStorage(wrappedValue: choice.standard, choice.key)
    }

    var body: some View {
        let shown = choice.valid(value), percent = shown.formatted(.percent.precision(.fractionLength(0)))
        HStack(spacing: 14) {
            Text(choice.title).fontWeight(.medium).accessibilityHidden(true)
            Slider(value: Binding(get: { shown }, set: { let new = ($0 * 100).rounded() / 100; if new != value { Prefs.set(choice, new) } }), in: 0.1...1) { Text(choice.title) }
                .labelsHidden().accessibilityValue(percent)
            Text(percent).monospacedDigit().foregroundStyle(Theme.quiet).frame(width: 42, alignment: .trailing).accessibilityHidden(true)
        }
        .help("Lower shows more of what is behind")
    }
}
