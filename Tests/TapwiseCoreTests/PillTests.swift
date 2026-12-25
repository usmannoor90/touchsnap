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
