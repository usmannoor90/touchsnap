import AppKit
import Testing
@testable import TapwiseCore

struct ShelfTests {
    private func url(_ path: String, folder: Bool = false) -> URL { URL(fileURLWithPath: path, isDirectory: folder) }

    @Test func newestFirstAndNothingTwice() {
        let a = url("/x/a"), b = url("/x/b"), c = url("/x/c")
        #expect(shelfAdding([a, b], to: []) == [a, b])
        #expect(shelfAdding([c], to: [a, b]) == [c, a, b])
        #expect(shelfAdding([b], to: [a, b]) == [b, a], "dropped again: it moves to the front")
        #expect(shelfAdding([a, a], to: []) == [a])
        #expect(shelfAdding([], to: [a]) == [a])
        // Finder gives a folder with a slash at the end, other apps without.
        #expect(shelfAdding([url("/x/f", folder: true)], to: [url("/x/f", folder: false)]).count == 1)
    }

    @Test func onlyANewDragWithFilesOpensIt() {
        #expect(isFileDrag(countAtPress: 4, count: 5, types: ["public.file-url", "public.utf8-plain-text"]))
        #expect(!isFileDrag(countAtPress: 5, count: 5, types: ["public.file-url"]), "moving a window: the last drag's files are still on the pasteboard")
        #expect(!isFileDrag(countAtPress: 4, count: 5, types: ["public.utf8-plain-text"]), "dragging text")
        #expect(!isFileDrag(countAtPress: 4, count: 5, types: []))
    }

    /// A new screenshot dragged from its preview lies in a hidden folder that macOS empties.
    @Test func aTemporaryFileIsCopiedToTheDesktop() throws {
        let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let hidden = root.appendingPathComponent("hidden"), desktop = root.appendingPathComponent("Desktop")
        for d in [hidden, desktop] { try fm.createDirectory(at: d, withIntermediateDirectories: true) }
        let shot = hidden.appendingPathComponent("Screenshot 1.png"), old = desktop.appendingPathComponent("Screenshot 1.png")
        try "new".write(to: shot, atomically: true, encoding: .utf8)
        try "old".write(to: old, atomically: true, encoding: .utf8)
        func kept(_ u: URL) -> URL? { shelfKeeping(u, temporary: [hidden.path + "/"], desktop: desktop) }

        let copy = try #require(kept(shot))
        #expect(copy.lastPathComponent == "Screenshot 1 2.png")
        #expect(try String(contentsOf: copy, encoding: .utf8) == "new")
        #expect(try String(contentsOf: old, encoding: .utf8) == "old", "nothing is replaced")
        #expect(kept(old) == old, "any other file stays where it is")
        let gone = hidden.appendingPathComponent("gone.png")
        #expect(kept(gone) == nil)
    }

    /// The disk is full, or macOS doesn't let TouchSnap use the Desktop.
    @Test func saysWhenACopyCouldNotBeSaved() throws {
        let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let shot = root.appendingPathComponent("Screenshot.png"), other = url("/x/a")
        try "new".write(to: shot, atomically: true, encoding: .utf8)
        let files = [shot, other]
        let kept = files.map { shelfKeeping($0, temporary: [root.path + "/"], desktop: root.appendingPathComponent("no such folder")) }
        #expect(kept == [nil, other])
        #expect(shelfNote(dropped: files, kept: kept) == .unsaved(1), "never says it kept a file that macOS will delete")
        #expect(shelfNote(dropped: files, kept: [url("/Desktop/Screenshot.png"), other]) == .kept(2, saved: 1))
        #expect(shelfNote(dropped: [other], kept: [other]) == .kept(1))
        #expect(ShelfNote.unsaved(1).detail != nil)
    }

    @Test func filesFinderDidNotMoveStay() {
        let a = url("/x/a"), b = url("/x/b")
        func stay(_ answer: NSDragOperation, finder: Bool = true) -> [URL] {
            shelfStaying([a, b], answer: answer, byFinder: finder) { $0 == b }
        }
        #expect(stay(.move) == [b] && stay(.generic) == [b], "b's name was taken, and Finder was told to stop")
        #expect(stay(.copy) == [] && stay(.link) == [], "done: the originals are meant to stay behind")
        #expect(stay(.generic, finder: false) == [], "another app read it where it is")
    }

    @Test func saysWhenACopyWentToTheDesktop() {
        #expect(ShelfNote.kept(2).detail == nil)
        #expect(ShelfNote.kept(1, saved: 1).detail == "A copy is saved on your Desktop")
        #expect(ShelfNote.kept(3, saved: 2).detail == "2 copies are saved on your Desktop")
    }

    @Test func saysWhatBecameOfTheFiles() {
        #expect(shelfNote(dragged: 1, gone: 1, copied: false, byFinder: true) == .moved(1, byFinder: true))
        #expect(shelfNote(dragged: 3, gone: 2, copied: false, byFinder: true) == .moved(2, byFinder: true), "Finder asks about the third")
        #expect(shelfNote(dragged: 2, gone: 0, copied: true, byFinder: false) == .copied(2))
        #expect(shelfNote(dragged: 1, gone: 0, copied: false, byFinder: true) == nil, "still there: don't say it moved")
        #expect(ShelfNote.moved(1, byFinder: true).title == "Moved 1 item")
        #expect(ShelfNote.moved(1, byFinder: true).detail != nil)
        #expect(ShelfNote.moved(1, byFinder: false).detail == nil, "Finder can't undo another app's move")
    }
}
