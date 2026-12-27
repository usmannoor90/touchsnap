import AppKit
import SwiftUI
import TapwiseCore

/// The top of the menu bar menu: is TouchSnap working, and a tile for each quick switch.
struct MenuPanel: View {
    let closeMenu: () -> Void
    @StateObject private var m = AppStatusModel()
    @StateObject private var note = Box<MenuNote?>(nil)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let width: CGFloat = 332

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                header
                noteLine
            }
            group("Trackpad") { ForEach(Prefs.trackpadTiles, id: \.key) { SwitchTile($0, show: show).disabled(m.paused) } }
            group("Finder") { ForEach(Prefs.finderTiles, id: \.key) { SwitchTile($0, show: show).disabled(m.paused) } }
            group("This Mac") {
                ForEach(Prefs.macTiles, id: \.key) { SwitchTile($0, show: show).disabled(m.paused) }
                Tile(title: "Start at login", symbol: "power", on: m.login, hint: "Opens TouchSnap when you sign in, so taps just work.", show: show) {
                    Prefs.setStartAtLogin(!m.login, closeMenu: closeMenu)
                    m.refresh()
                    show(.changed("Start at login", m.login, m.login ? "TouchSnap opens when you sign in." : "Open TouchSnap yourself after you sign in."))
                }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(width: Self.width)
        .onReceive(SetupState.tick) { _ in m.refresh() }
        .onReceive(AppStatusModel.tapTick) { _ in m.watchTaps() }
    }

    /// Explains the switch under the pointer, then says what a click changed. Always as high, so nothing jumps.
    private var noteLine: some View {
        let n = note.value ?? .hint(m.paused ? "Press play to use these again." : "Point at a switch to see what it does.")
        return n.text.font(.callout).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 36, maxHeight: 36, alignment: .leading)
            .padding(.horizontal, 4)
            .animation(Theme.motion(reduced: reduceMotion), value: n)
    }

    private func show(_ n: MenuNote?) {
        // Moving away clears an explanation, but what a click did stays until the next tile.
        if n == nil, note.value?.isChange == true { return }
        note.value = n
        if n?.isChange == true { m.kind = .click; m.gestures += 1 }  // the card ripples, as for a tap
    }

    private func group<T: View>(_ title: String, @ViewBuilder _ tiles: () -> T) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.quiet).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) { tiles() }
        }
    }

    private var header: some View {
        let broken = !m.paused && StatusInfo.needsAttention
        return HStack(spacing: 10) {
            Image(systemName: m.paused ? "hand.raised.slash" : broken ? "exclamationmark" : "hand.tap")
                .font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.text)
                .frame(width: 42, height: 32).silverPad(8).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(m.status.title).font(.headline)
                Text(m.status.detail).font(.caption)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button {
                Engine.shared.paused.toggle()
                (NSApp.delegate as? AppDelegate)?.updateIcon()
                m.refresh()
                show(.changed("TouchSnap", !m.paused, m.paused ? "Your trackpad is back to macOS\u{2019}s way." : "It handles your taps again."))
            } label: {
                Image(systemName: m.paused ? "play.fill" : "pause.fill").font(.system(size: 12, weight: .semibold)).morphingSymbol()
                    .foregroundStyle(Theme.text).frame(width: 30, height: 30)
                    .background(.white, in: Circle()).contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .help(m.paused ? "Resume TouchSnap" : "Pause TouchSnap")
            .accessibilityLabel(m.paused ? "Resume TouchSnap" : "Pause TouchSnap")
        }
        .foregroundStyle(.white)
        .padding(10)
        .background { TapBackdrop(pulse: m.gestures, kind: m.kind).saturation(m.paused || broken ? 0.35 : 1) }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// The line under the status card.
private enum MenuNote: Equatable {
    case hint(String)
    case changed(String, Bool, String)  // what, on or off, what that means

    var isChange: Bool { if case .changed = self { return true } else { return false } }
    var text: Text {
        switch self {
        case .hint(let s): return Text(s).foregroundColor(Theme.quiet)
        case .changed(let name, let on, let meaning):
            return Text("\(name) is \(on ? "on" : "off"). ").fontWeight(.semibold) + Text(meaning)
        }
    }

    /// What each switch means, short enough for two lines: when on (also the explanation), and when off.
    static let meanings: [String: (on: String, off: String)] = [
        "tapToClick": ("A light tap clicks.", "Press the trackpad down to click."),
        "multiTap": ("Two taps open, three select a line.", "Every tap is a single click."),
        "tapDrag": ("Tap, touch again and slide to move things.", "Tap and slide only moves the pointer."),
        "rightClick": ("Tap with two fingers to open a menu.", "A two-finger tap does nothing."),
        "finderKeys": ("In Finder, Return opens and Delete goes back.", "Return renames again."),
        "finderCut": ("In Finder, \u{2318}X cuts files and \u{2318}V moves them.", "\u{2318}X no longer cuts files."),
        "raiseDoubleClick": ("Double-taps can be slower. Restart Finder once.", "The timing stays until you change it in System Settings."),
    ]
}

/// One quick switch, kept in step with the window's.
private struct SwitchTile: View {
    let toggle: Toggle_
    let show: (MenuNote?) -> Void
    @AppStorage private var on: Bool

    init(_ toggle: Toggle_, show: @escaping (MenuNote?) -> Void) {
        self.toggle = toggle
        self.show = show
        _on = AppStorage(wrappedValue: true, toggle.key)
    }

    var body: some View {
        let meaning = MenuNote.meanings[toggle.key] ?? (toggle.detail, "")
        Tile(title: toggle.short, symbol: toggle.symbol, on: on, hint: meaning.on, show: show) {
            let now = !on
            Prefs.set(toggle, now)
            show(.changed(toggle.short, now, now ? meaning.on : meaning.off))
        }
    }
}

private struct Tile: View {
    let title: String, symbol: String
    let on: Bool
    let hint: String
    let show: (MenuNote?) -> Void
    let action: () -> Void
    @StateObject private var hover = Box(false)
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button(action: action) {
            HStack(spacing: 8) {
                // On: filled. Off: only a ring, so it isn't told by color alone.
                Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(on ? Color.white : .primary)
                    .frame(width: 26, height: 26)
                    .background { if on { Circle().fill(Theme.fill) } else { Circle().strokeBorder(.primary.opacity(0.3)) } }
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
                    Text(on ? "On" : "Off").font(.caption).foregroundStyle(Theme.quiet)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 44)
            .background(on ? Theme.picked : Color.primary.opacity(0.06), in: shape)
            .overlay { shape.fill(Color.primary.opacity(hover.value && enabled ? 0.07 : 0)) }
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(PressStyle())
        .onHover { inside in
            hover.value = inside
            show(inside && enabled ? .hint(hint) : nil)
        }
        .animation(.easeInOut(duration: 0.18), value: on)
        .accessibilityLabel(title)
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityHint(hint)
    }
}

/// The panel in the real menu. macOS's glass alone is too light for the words over a bright window, so a shade of the page goes behind everything in the menu.
final class MenuHost: NSHostingView<MenuPanel> {
    private var back: NSView?

    required init(rootView: MenuPanel) {
        super.init(rootView: rootView)
        frame.size = fittingSize
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        back?.removeFromSuperview()
        back = nil
        guard let all = window?.contentView, all !== self else { return }
        let v = NSHostingView(rootView: Theme.page.opacity(0.72))
        v.frame = all.bounds
        v.autoresizingMask = [.width, .height]
        all.addSubview(v, positioned: .below, relativeTo: nil)
        back = v
    }
}
