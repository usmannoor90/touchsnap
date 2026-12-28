import AppKit
import Testing
@testable import Tapwise
@testable import TapwiseCore

@Suite(.serialized) @MainActor struct PillTests {
    /// Over a full-screen app the shelf is small; back on the desktop it is whole again.
    @Test func shelfIsWholeAgainAfterAFullScreenApp() {
        let m = PillModel()
        #expect(!m.wanted)
        m.catching = true
        #expect(m.wanted && m.showsFiles, "a file drag opens the place to drop")
        m.catching = false; m.shelf = [URL(fileURLWithPath: "/tmp/a")]; m.shelfOpen = true
        #expect(m.showsFiles)
        m.hidden = true; m.shelfAway = true
        #expect(m.wanted && !m.showsFiles)
        m.hidden = false; m.shelfAway = false
        #expect(m.showsFiles)
    }

    /// The last file on the shelf was deleted: the pill stays a moment to say so.
    @Test func saysThatAFileIsGone() {
        let m = PillModel()
        m.note = .missing(1)
        #expect(m.wanted)
        m.note = nil
        #expect(!m.wanted)
    }

    @Test func noWindowUntilThereIsSomethingToShow() {
        _ = NSApplication.shared
        let pill = CutPill(), before = NSApp.windows.count
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
        #expect(NSApp.windows.count == before)
        withExtendedLifetime(pill) {}
    }
}

/// The three places for the shelf (ShelfPlace).
@Suite struct ShelfPlaceTests {
    let screen = CGRect(x: 100, y: 60, width: 1280, height: 680)  // a small one, beside another

    @Test func itsEdgeStaysPutWhileItGrows() {
        let small = CGSize(width: 220, height: 36), big = CGSize(width: 460, height: 132)
        func both(_ p: ShelfPlace, _ s: CGPoint) -> (CGRect, CGRect) { (pillRect(small, p, spot: s, in: screen), pillRect(big, p, spot: s, in: screen)) }
        var (a, b) = both(.notch, .zero)
        #expect(a.maxY == screen.maxY && b.maxY == screen.maxY && a.midX == screen.midX && b.midX == screen.midX)
        (a, b) = both(.side, CGPoint(x: 1, y: 0.5))
        #expect(a.maxX == screen.maxX && b.maxX == screen.maxX && abs(a.midY - b.midY) < 0.01)
        (a, b) = both(.side, CGPoint(x: 0.2, y: 0.5))
        #expect(a.minX == screen.minX && b.minX == screen.minX)
        (a, b) = both(.floating, CGPoint(x: 0.3, y: 0.2))
        #expect(abs(a.minY - b.minY) < 0.01 && abs(a.minX - b.minX) < 0.01, "low on the left it grows up and to the right")
        (a, b) = both(.floating, CGPoint(x: 0.9, y: 0.8))
        #expect(abs(a.maxY - b.maxY) < 0.01 && abs(a.maxX - b.maxX) < 0.01, "high on the right it grows down and to the left")
        (a, b) = both(.floating, CGPoint(x: 0.5, y: 0.8))
        #expect(abs(a.midX - b.midX) < 0.01, "in the middle it grows both ways")
    }

    @Test func staysWhereItWasLetGo() {
        for (size, x, y) in [(CGSize(width: 460, height: 132), 400.0, 90.0), (CGSize(width: 460, height: 132), 700, 500), (CGSize(width: 460, height: 132), 500, 340),
                             (CGSize(width: 220, height: 36), 112, 90), (CGSize(width: 220, height: 36), 1148, 600)] {  // small, close to the edges
            let r = CGRect(origin: CGPoint(x: x, y: y), size: size)
            let back = pillRect(size, .floating, spot: pillSpot(r, .floating, in: screen), in: screen)
            #expect(abs(back.minX - x) < 0.01 && abs(back.minY - y) < 0.01, "\(x), \(y)")
        }
        #expect(pillSpot(CGRect(x: 120, y: 300, width: 212, height: 200), .side, in: screen).x < 0.5, "let go on the left: the left edge")
    }

    /// Wherever it is let go, and whatever is in it, all of it can be reached.
    @Test @MainActor func neverLeavesTheScreen() {
        let files = (0..<30).map { URL(fileURLWithPath: "/tmp/\($0)") }
        for place in [ShelfPlace.side, .floating] {
            let m = PillModel()
            m.place = place; m.open = true
            for (cut, expanded, shelf) in [(0, false, 0), (3, false, 0), (30, false, 1), (30, true, 0), (30, false, 30)] {
                m.urls = Array(files.prefix(cut)); m.expanded = expanded; m.shelf = Array(files.prefix(shelf)); m.shelfOpen = true
                m.catching = shelf == 0
                for x in [-1.0, 0, 0.5, 1, 2] { for y in [-1.0, 0, 0.49, 0.5, 1, 2] {
                    #expect(screen.contains(pillRect(m.size, place, spot: CGPoint(x: x, y: y), in: screen)), "\(place) \(cut) \(expanded) \(shelf) \(m.size) at \(x), \(y)")
                } }
            }
        }
    }
}

struct ShelfLookTests {
    /// The shelf's look is stored on users' Macs under these names since 2.20.0; the window must not share them.
    @Test func looksKeepTheirOwnSettings() {
        #expect(Look.shelf.all.map(\.key) + Look.shelf.ownKeys == ["shelfStyle", "shelfColor", "shelfColor2", "shelfDirection", "shelfDark", "shelfOpacity", "shelfCenter", "shelfOwnColor", "shelfOwnColor2"])
        #expect(Set(Choice.all.map(\.key)).count == Choice.all.count)
        #expect(Look.shelf.color.standard == ShelfLook.black && Look.window.color.standard == ShelfLook.none)
    }

    /// Dark words on a dark color can't be read: one color is enough to make it dark, but a second one counts only in a gradient.
    @Test func lightWordsGoOnColors() {
        #expect(Look.window.followsMac && Look.path.followsMac && !Look.shelf.followsMac)
        let path = Look.path, none = ShelfLook.none, black = ShelfLook.black, before = [path.style, path.color, path.color2].map(\.current)
        defer { path.style.apply(before[0]); path.color.apply(before[1]); path.color2.apply(before[2]) }
        for (style, first, second, dark) in [(0.0, none, black, false), (0, black, none, true), (2, none, black, true), (2, none, none, false)] {
            path.style.apply(style); path.color.apply(first); path.color2.apply(second)
            #expect(path.isDark == dark, "\(style) \(first) \(second)")
        }
    }

    /// The slider only gets denser, up to solid, and what was picked in the old Darkness menu is still there and looks as it did.
    @Test func opacitySliderKeepsOldPicks() {
        for look in [Look.shelf, .window, .path] {
            #expect(look.dark.standard == 0.4 && look.opacity.standard == 1)
            for old in [0.4, 0.6, 0.8] { #expect(look.dark.valid(old) == old) }
            for black in [true, false] { for veil in [0, 0.72] {
                let all = look.dark.options.map { lookOpacity($0.value, black: black, veil: veil) }
                #expect(zip(all, all.dropFirst()).allSatisfy { $0 <= $1 } && all.last! == 1 && all.first! < 0.25)
            } }
        }
        #expect(abs(lookOpacity(0.4, black: false, veil: 0.72) - 0.8656) < 1e-9 && abs(lookOpacity(0.6, black: true, veil: 0) - 0.6) < 1e-9)
        let bare = Look.path.dark.options.map { lookShade($0.value, veil: 0.65) }  // no color: from nothing, over the old shade, to solid
        #expect(bare.first! == 0 && abs(lookShade(0.4, veil: 0.65) - 0.65) < 1e-9 && abs(bare.last! - 1) < 1e-9 && zip(bare, bare.dropFirst()).allSatisfy { $0 < $1 })
    }

    /// The cream words (85% for the small ones) read on every color, and the icons too, also with the user's own color.
    @Test func wordsReadOnEveryColor() {
        func light(_ hex: Int) -> Double {
            zip([16, 8, 0], [0.2126, 0.7152, 0.0722]).reduce(0) { sum, part in
                let c = Double(hex >> part.0 & 255) / 255
                return sum + part.1 * (c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4))
            }
        }
        func contrast(_ a: Int, _ b: Int) -> Double { (max(light(a), light(b)) + 0.05) / (min(light(a), light(b)) + 0.05) }
        func over(_ top: Int, _ under: Int) -> Int {
            [16, 8, 0].reduce(0) { $0 | Int(Double(top >> $1 & 255) * 0.85 + Double(under >> $1 & 255) * 0.15) << $1 }
        }
        #expect(ShelfLook.shade(ShelfLook.black, own: 0, deep: true) == 0)
        for own in [0xFF0000, 0x0000FF, 0xFFFF00, 0x000000, 0xFFFFFF, 0xE0457B] {
            for (name, c) in Look.shelf.color.options {
                for deep in [true, false] {
                    let back = ShelfLook.shade(c, own: own, deep: deep), words = contrast(over(0xF3EBD6, back), back), icons = contrast(ShelfLook.accent(c, own: own), back)
                    #expect(words >= 4.5 && icons >= 4.5, "\(name) \(String(own, radix: 16)) \(words) \(icons)")
                }
            }
        }
    }
}
