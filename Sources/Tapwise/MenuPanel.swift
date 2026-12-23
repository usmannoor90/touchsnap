import AppKit
import SwiftUI
import TapwiseCore

/// The top of the menu bar menu: is TouchSnap working, and a tile for each quick switch.
/// Solid tiles, because the menu itself is glass and text must read over any window.
struct MenuPanel: View {
    let closeMenu: () -> Void
    @StateObject private var m = AppStatusModel()
    static let width: CGFloat = 332

    var body: some View {
        VStack(spacing: 10) {
            header
            group("Trackpad") { ForEach(Prefs.trackpadTiles, id: \.key) { SwitchTile($0).disabled(m.paused) } }
            group("Finder") { ForEach(Prefs.finderTiles, id: \.key) { SwitchTile($0).disabled(m.paused) } }
            group("This Mac") {
                ForEach(Prefs.macTiles, id: \.key) { SwitchTile($0).disabled(m.paused) }
                Tile(title: "Start at login", symbol: "power", on: m.login) {
                    // macOS may answer with an alert, which can't show over an open menu.
                    closeMenu()
                    DispatchQueue.main.async { Prefs.setStartAtLogin(!Prefs.startAtLogin) }
                }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(width: Self.width)
        .onReceive(SetupState.tick) { _ in m.refresh() }
        .onReceive(AppStatusModel.tapTick) { _ in m.watchTaps() }
    }

    private func group<T: View>(_ title: String, @ViewBuilder _ tiles: () -> T) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.primary).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) { tiles() }
        }
    }

    private var header: some View {
        let broken = !m.paused && StatusInfo.needsAttention
        return HStack(spacing: 10) {
            Image(systemName: m.paused ? "hand.raised.slash" : broken ? "exclamationmark" : "hand.tap")
                .font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.ink)
                .frame(width: 42, height: 32).creamPad(8).accessibilityHidden(true)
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
            } label: {
                Image(systemName: m.paused ? "play.fill" : "pause.fill").font(.system(size: 12, weight: .semibold)).morphingSymbol()
                    .foregroundStyle(Theme.ink).frame(width: 30, height: 30)
                    .background(Theme.cream, in: Circle()).contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .help(m.paused ? "Resume TouchSnap" : "Pause TouchSnap")
            .accessibilityLabel(m.paused ? "Resume TouchSnap" : "Pause TouchSnap")
        }
        .foregroundStyle(.white)
        .padding(10)
        .background { TapBackdrop(pulse: m.gestures).saturation(m.paused || broken ? 0.35 : 1) }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// One quick switch, kept in step with the window's.
private struct SwitchTile: View {
    let toggle: Toggle_
    @AppStorage private var on: Bool

    init(_ toggle: Toggle_) {
        self.toggle = toggle
        _on = AppStorage(wrappedValue: true, toggle.key)
    }

    var body: some View {
        Tile(title: toggle.short, symbol: toggle.symbol, on: on) { Prefs.set(toggle, !on) }
            .help(toggle.title)
    }
}

private struct Tile: View {
    let title: String, symbol: String
    let on: Bool
    let action: () -> Void
    @StateObject private var hover = Box(false)
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .frame(width: 26, height: 26)
                    .background(on ? Theme.fill : Color.primary.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
                    Text(on ? "On" : "Off").font(.caption).foregroundStyle(Theme.quiet)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 42)
            .background(Theme.tile, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(hover.value && enabled ? 0.07 : 0)) }
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(PressStyle())
        .onHover { hover.value = $0 }
        .animation(.easeInOut(duration: 0.18), value: on)
        .accessibilityLabel(title)
        .accessibilityValue(on ? "On" : "Off")
    }
}
