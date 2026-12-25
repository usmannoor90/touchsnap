import AppKit
import Carbon.HIToolbox
import QuickLookThumbnailing
import SwiftUI
import TapwiseCore

/// What is cut, from ⌘X or the right-click menu's Cut. The files sit on the
/// clipboard (as with Copy), so ⌘V in Finder becomes its own Move Item Here, and
/// right-click Paste Here moves them too. Cut files get a scissors badge in Finder
/// and a pill at the top of the screen says what is waiting.
final class CutBoard: ObservableObject {
    static let shared = CutBoard()
    @Published private(set) var items: [URL] = []
    private var clipboardCount = 0
    private var watch: Timer?
    private let pill = CutPill.shared

    func start() {
        finderCutHandler = { [weak self] action in
            switch action {
            case .cut:
                // ⌘C is reaching Finder: wait for it to put the files on the clipboard.
                // shortcut: read here, just after the key; if Finder already copied by now the
                // cut is missed (the copy still happened), never the reverse. Poll from the tap if that shows up.
                self?.waitForFinderCopy(since: NSPasteboard.general.changeCount)
            case .copy:
                // ⌘C paused the cut: it ends if Finder copied something, else it's back on.
                self?.endCutIfFinderCopies()
            case .paste:
                // Finder is moving them now (with its own progress and Undo).
                self?.pasted()
            case .cancel:
                self?.clear()
            }
        }
        updateKeys()
        DistributedNotificationCenter.default().addObserver(
            forName: .init(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main
        ) { [weak self] _ in self?.updateKeys() }
        post()
    }

    /// Right-click Cut: put the files on the clipboard so ⌘V moves them as well.
    func cut(_ urls: [URL]) {
        guard !urls.isEmpty else { return clear() }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
        set(urls)
    }

    /// Hands the cut items over for right-click Paste Here, and forgets them.
    func takeForPaste() -> [URL] {
        let all = items
        clear()
        return all
    }

    /// After ⌘V: Finder moves the files. Say so once they have left, or just
    /// fade out if Finder is still busy (a big copy, or asking about a name clash).
    private func pasted() {
        let moving = items
        items = []
        cutPending = false
        watch?.invalidate()
        post()
        var tries = 0
        watch = every(0.25) { [weak self] t in
            tries += 1
            if !moving.contains(where: rcExists) {
                t.invalidate(); self?.pill.moved(moving.count, byFinder: true)
            } else if tries > 20 {
                t.invalidate(); self?.pill.hide()
            }
        }
    }

    /// Right-click Paste Here started: to another drive it copies, which can take minutes.
    func movingByPasteHere(_ count: Int) { pill.moving(count) }

    /// Right-click Paste Here finished. TouchSnap moved the files, so Finder's ⌘Z can't undo it.
    /// Not when something else was cut meanwhile: the pill is showing that.
    /// Nor while another move runs: the pill keeps saying so.
    func movedByPasteHere(_ count: Int, moreRunning: Bool) {
        guard !moreRunning else { return }
        pill.moveEnded()
        guard items.isEmpty else { return }
        if count > 0 { pill.moved(count, byFinder: false) } else { pill.hide() }
    }

    /// Paste Here couldn't move these: they are cut again, so the user can paste them elsewhere.
    func pasteFailed(_ urls: [URL]) {
        let again = cutAgain(failed: urls, cutNow: items, countAtPaste: clipboardCount,
                             count: NSPasteboard.general.changeCount, exists: rcExists)
        if !again.isEmpty { cut(again) }
    }

    /// The × on one file in the pill: the rest stay cut, and on the clipboard.
    func remove(_ url: URL) { cut(items.filter { $0 != url }) }

    func clear() {
        guard !items.isEmpty || cutPending else { return }
        set([])
    }

    /// The "Show what's cut" switch changed: follow it now, not at the next cut.
    func pillSwitched() {
        if features.cutPill && !items.isEmpty { pill.show(items) } else { pill.hide() }
    }

    private var copyWait: Timer?

    /// Takes the files once Finder put them on the clipboard; nothing if it never does.
    private func waitForFinderCopy(since count: Int) {
        copyWait?.invalidate()
        let start = Date()
        copyWait = every(0.05) { [weak self] t in
            switch cutClipboardStep(countAtCut: count, count: NSPasteboard.general.changeCount,
                                    waited: Date().timeIntervalSince(start)) {
            case .take: t.invalidate(); self?.takeFromClipboard()
            case .giveUp: t.invalidate()
            case .wait: break
            }
        }
    }

    private func endCutIfFinderCopies() {
        let count = clipboardCount, start = Date()
        copyWait?.invalidate()
        copyWait = every(0.05) { [weak self] t in
            guard let self else { return t.invalidate() }
            switch cutClipboardStep(countAtCut: count, count: NSPasteboard.general.changeCount,
                                    waited: Date().timeIntervalSince(start)) {
            case .take: t.invalidate(); self.clear()
            case .giveUp: t.invalidate(); cutPending = !self.items.isEmpty
            case .wait: break
            }
        }
    }

    private func takeFromClipboard() {
        let urls = NSPasteboard.general.readObjects(forClasses: [NSURL.self],
                                                    options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        set(urls)
    }

    private func set(_ urls: [URL]) {
        items = urls
        cutPending = !urls.isEmpty
        clipboardCount = NSPasteboard.general.changeCount
        post()
        watch?.invalidate()
        if urls.isEmpty {
            pill.hide()
        } else {
            if features.cutPill { pill.show(urls) }
            // Copying something else, or the files moving away, ends the cut.
            watch = every(0.5) { [weak self] _ in
                guard let self else { return }
                self.pill.updateHint()
                if cutEnded(countAtCut: self.clipboardCount, count: NSPasteboard.general.changeCount,
                            items: self.items, exists: rcExists) {
                    self.clear()
                }
            }
        }
    }

    /// Tells the Finder extension, for its badges and "Paste N Items Here". Every app
    /// hears the broadcast, so it carries the count; the paths go in a file only we
    /// and the extension can read.
    func post() {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(RCNames.cutPath)
        try? Data(rcCutMessage(items).utf8).write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        DistributedNotificationCenter.default().postNotificationName(
            .init(RCNames.cutChanged), object: rcCutBroadcast(items), userInfo: nil, deliverImmediately: true)
    }

    /// ⌘X sends ⌘C to Finder and Delete sends ⌘[: find those keys on the current keyboard layout.
    private func updateKeys() {
        if let c = currentKeycode(of: "c") { copyKeycode = c }
        backKeycode = currentKeycode(of: "[")
    }
}

func currentKeycode(of c: Character) -> Int64? {
    guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
          let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
    return keycode(of: c, layout: Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data, keyboardType: UInt32(LMGetKbdType()))
}

/// The pill at the top of the screen, hanging from the notch on Macs that have
/// one. In Finder it shows each cut file with its preview and its own ×; in other
/// apps it stays small, as a reminder. The Shelf shows in it too, below what is cut,
/// and stays open in every app until the user makes it small.
final class CutPill {
    static let shared = CutPill()
    private let model = PillModel()
    private var panel: NSPanel?
    private var hideLater: DispatchWorkItem?
    private var settle: DispatchWorkItem?

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.update() }
        // The pill lives on one desktop at a time (macOS left an "every desktop" window behind):
        // once a switch has ended, bring it to the desktop now on screen.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if let p = self?.panel, self?.model.open == true { p.orderOut(nil); p.orderFrontRegardless() }
                self?.update()
            }
        }
    }

    func show(_ urls: [URL]) {
        hideLater?.cancel()
        // A new cut opens at the size chosen in settings; changes to this cut keep the user's size.
        if model.urls.isEmpty || model.moved != nil || model.moving != nil { model.small = !features.cutPillFull }
        model.moved = nil
        model.moving = nil
        model.urls = urls
        updateHint()
        if urls.count <= PillModel.shown { model.expanded = false }
        loadPreviews(urls.prefix(PillModel.shown))
        update()
    }

    private func loadPreviews(_ urls: ArraySlice<URL>) {
        for url in urls where model.previews[url] == nil {
            model.previews[url] = NSWorkspace.shared.icon(forFile: url.path)
            // Real previews for photos, PDFs and the like.
            let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 64, height: 64),
                                                   scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail)
            QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
                guard let image = rep?.nsImage else { return }
                DispatchQueue.main.async { self?.model.previews[url] = image }
            }
        }
    }

    // MARK: The shelf

    /// Files are being dragged (or no longer): the place to drop them.
    func catching(_ on: Bool) {
        guard model.catching != on else { return }
        if on { dragScreen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } }
        present { self.model.catching = on; self.model.over = false }
        // Above other apps' notch windows while it waits for a drop.
        panel?.level = on ? .popUpMenu : .statusBar
        if on { panel?.orderFrontRegardless() }
    }

    var isUnderPointer: Bool { panel?.isVisible == true && panel?.frame.contains(NSEvent.mouseLocation) == true }

    func over(_ on: Bool) {
        guard model.over != on else { return }
        withAnimation(Theme.motion(reduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) { model.over = on }
    }

    /// Where files are dragged; the pill stays there until another app comes to the front.
    private var dragScreen: NSScreen?
    private var noteLater: DispatchWorkItem?

    /// `note`: what just happened, shown for a moment. After a drop the whole shelf opens.
    func shelf(_ urls: [URL], _ note: ShelfNote?) {
        var dropped = false
        if case .kept = note { dropped = true }
        // A file that comes back later may have changed: it gets a new picture.
        model.previews = model.previews.filter { urls.contains($0.key) || model.urls.contains($0.key) }
        loadPreviews(urls.prefix(20))  // shortcut: later ones show their plain icon, load on scroll if shelves get that long
        present {
            self.model.shelf = urls
            self.model.note = note
            if dropped { self.model.shelfOpen = true; self.model.shelfAway = false }
        }
        hideNote(after: dropped && note?.detail == nil ? 1.6 : 3)
    }

    private func hideNote(after seconds: Double) {
        noteLater?.cancel()
        guard model.note != nil else { return }
        let w = DispatchWorkItem { [weak self] in self?.present { self?.model.note = nil } }
        noteLater = w
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: w)
    }

    // MARK: Its place

    /// Picked in the settings: it shows itself there for a moment.
    func placeChanged() {
        panel?.orderOut(nil)
        model.open = false
        present { self.model.note = .here(.current) }
        hideNote(after: 4)
    }

    /// How far the user has dragged the side bar or the floating pill so far.
    private var nudge = CGSize.zero
    /// Grabbed while it still glides back from the last drag: how far it was from its place.
    private var grab: CGSize?

    func dragged(to d: CGSize) {
        noteLater?.cancel()  // gone under the pointer, it could not be let go
        guard let p = panel, let screen else { return }
        if grab == nil {
            let now = p.frame, rest = frame(model.size, on: screen)
            grab = now.size == rest.size ? CGSize(width: now.minX - rest.minX, height: now.minY - rest.minY) : .zero
            NSAnimationContext.runAnimationGroup { $0.duration = 0; p.animator().setFrame(now, display: true) }  // ends the glide, or the two would fight
        }
        nudge = CGSize(width: d.width + (grab?.width ?? 0), height: d.height + (grab?.height ?? 0))
        // From where the drag began: macOS drops the fraction of a point, and step by step that adds up to a shelf left behind.
        p.setFrame(frame(model.size, on: screen), display: true)
    }

    func dragEnded() {
        let place = ShelfPlace.current
        guard let from = screen else { return }
        let r = pillRect(model.size, place, spot: Prefs.spot(place), in: from.visibleFrame).offsetBy(dx: nudge.width, dy: nudge.height)
        let to = NSScreen.screens.first { $0.frame.contains(CGPoint(x: r.midX, y: r.midY)) } ?? from
        nudge = .zero
        grab = nil
        Prefs.setSpot(pillSpot(r, place, in: to.visibleFrame), place)
        dragScreen = to
        present(sliding: true) {}
        hideNote(after: 3)
    }

    /// ⌘V and Esc work on the cut only while the keys are on; Pause can change that at any time.
    func updateHint() {
        let on = features.finderCut && !Engine.shared.paused
        if model.keysOn != on { model.keysOn = on }
    }

    /// The Paste Here move still running. A newer cut may cover it; hide() brings it back.
    private var running: Int?

    /// Paste Here is moving files: stays until moveEnded().
    func moving(_ count: Int) {
        running = count
        guard features.cutPill else { return }
        hideLater?.cancel()
        model.moved = nil
        model.moving = count
        update()
    }

    func moveEnded() { running = nil }

    /// The paste finished: a green check, then the pill tucks away.
    func moved(_ count: Int, byFinder: Bool) {
        guard features.cutPill else { return hide() }
        model.canUndo = byFinder
        present { self.model.moving = nil; self.model.moved = count }
        let w = DispatchWorkItem { [weak self] in self?.hide() }
        hideLater = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: w)
    }

    func hide() {
        hideLater?.cancel()
        let still = features.cutPill ? running : nil
        present {
            self.model.urls = []
            self.model.moved = nil
            self.model.moving = nil
            self.model.expanded = false
        }
        model.previews = model.previews.filter { model.shelf.contains($0.key) }
        if let still { moving(still) }
    }

    private func update() {
        if !model.catching { dragScreen = nil }
        guard model.open || !model.urls.isEmpty || !model.shelf.isEmpty || model.moving != nil else { return }  // nothing to show yet: no window
        // Shown in every app while something is cut; outside Finder only small, as a
        // reminder, and not over a full-screen app such as a video. There the shelf is small.
        let front = NSWorkspace.shared.frontmostApplication
        let away = front?.bundleIdentifier != "com.apple.finder"
        let hidden = away && front.map { appIsFullScreen($0.processIdentifier) } == true
        present {
            self.model.away = away
            self.model.hidden = hidden
            self.model.shelfAway = hidden
        }
    }

    private var screen: NSScreen? { NSScreen.screens.first { $0 == dragScreen } ?? NSScreen.main }

    /// Grows out of the notch on a spring, and shrinks back into it, like the
    /// Dynamic Island. SwiftUI animates the shape; the clear window around it is
    /// made big enough at once and trimmed once the spring has settled.
    /// `sliding`: the window itself glides, back to the edge after a drag.
    private func present(sliding: Bool = false, _ change: () -> Void) {
        guard let screen else { return }
        let place = ShelfPlace.current, spot = Prefs.spot(place)
        let notch = place == .notch ? screen.safeAreaInsets.top : 0
        model.place = place
        model.left = place == .side && spot.x < 0.5
        model.up = place == .floating && spot.y < 0.5
        model.across = place != .floating || (1 / 3...2 / 3).contains(spot.x) ? .center : spot.x < 0.5 ? .leading : .trailing
        let p = panel ?? makePanel(frame(model.size, on: screen))
        panel = p
        model.notch = notch
        if let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            model.notchWidth = screen.frame.width - l.width - r.width
        }
        let before = model.size
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(Theme.motion(reduced: reduce)) {
            change()
            model.open = model.wanted
        }
        let visible = model.open
        let after = model.size
        let now = frame(CGSize(width: max(before.width, after.width), height: max(before.height, after.height)), on: screen)
        if sliding, !reduce { NSAnimationContext.runAnimationGroup { $0.duration = 0.3; p.animator().setFrame(now, display: true) } } else { p.setFrame(now, display: true) }
        if visible && !p.isVisible { p.orderFrontRegardless() }
        settle?.cancel()
        let w = DispatchWorkItem { [weak self, weak p] in
            guard let self, let p else { return }
            p.setFrame(self.frame(self.model.size, on: screen), display: true)
            // Out of the way, not ignoresMouseEvents: once that is set, the clear edge around the pill takes clicks too.
            if !self.model.open { p.orderOut(nil) }
        }
        settle = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }

    /// The window of a pill of this size, with the margin around it.
    private func frame(_ s: CGSize, on screen: NSScreen) -> NSRect {
        let place = model.place, m = PillModel.margin
        var area = place == .notch ? screen.frame : screen.visibleFrame
        if place == .notch, screen.safeAreaInsets.top == 0 { area.size.height = screen.visibleFrame.maxY - 6 - area.minY }
        let r = pillRect(s, place, spot: Prefs.spot(place), in: area).offsetBy(dx: nudge.width, dy: nudge.height)
        let left = model.left ? 0 : m, right = place == .side && !model.left ? 0 : m  // none past the edge it is attached to
        return NSRect(x: r.minX - left, y: r.minY - m, width: r.width + left + right, height: r.height + m + (place == .notch ? 0 : m))
    }

    private func makePanel(_ frame: NSRect) -> NSPanel {
        let p = GlassPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false  // the shape draws its own, so it follows the animation
        p.collectionBehavior = [.moveToActiveSpace, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.appearance = NSAppearance(named: .darkAqua)  // dark glass, below the black of the notch
        let content = NSHostingView(rootView: CutPillView(model: model, onExpand: { [weak self] open in
            self?.present { self?.model.expanded = open }
        }, onSmall: { [weak self] small in
            self?.present { self?.model.small = small; self?.model.away = false }
        }, onShelf: { [weak self] open in
            if open { Shelf.shared.dropMissing() }
            self?.present { self?.model.shelfOpen = open && !Shelf.shared.items.isEmpty; self?.model.shelfAway = false }
        }))
        content.sizingOptions = []  // the pill sets the window's size
        p.contentView = ShelfDropView(content)
        return p
    }
}

/// macOS draws glass flat and grey in a window that isn't active, and the pill's never is: it must not take the keyboard.
/// This only changes how it is drawn. Not public: if a macOS drops it, the glass is flat again and nothing else changes.
final class GlassPanel: NSPanel {
    @objc(hasKeyAppearance) func drawnAsActive() -> Bool { true }
}

final class PillModel: ObservableObject {
    static let shown = 4  // files with their own card; the rest count as "+N"
    @Published var urls: [URL] = []
    @Published var previews: [URL: NSImage] = [:]
    @Published var moved: Int?
    @Published var moving: Int?  // Paste Here is still working on these
    @Published var canUndo = false  // Finder moved them, so its ⌘Z puts them back
    @Published var keysOn = true
    @Published var expanded = false  // "+N" clicked: every cut file in a list
    @Published var small = false  // just the count, so it hides less of the window below
    @Published var away = false  // another app is in front: small, as a reminder
    var isSmall: Bool { small || away }
    @Published var notch: CGFloat = 0  // the top edge meets the notch when > 0
    @Published var open = false  // false: tucked into the notch (or gone, without one)
    @Published var hidden = false  // over a full-screen app, such as a video: only the shelf, so its files stay in reach
    // The shelf
    @Published var shelf: [URL] = []
    @Published var shelfOpen = false  // its files, not just the count
    @Published var shelfAway = false  // a full-screen app is in front: small, until it is opened there
    var showsFiles: Bool { shelfOpen && !shelfAway || catching }
    @Published var catching = false  // files are being dragged: the place to drop them
    @Published var over = false  // and they are above it
    @Published var note: ShelfNote?  // what just happened

    /// Is there something to show?
    var wanted: Bool { cutSize != nil || shelfSize != nil }

    /// What is cut, and what is on the shelf; nil when there is nothing to show.
    var cutSize: CGSize? {
        if moved != nil || moving != nil && !hidden { return CGSize(width: width, height: place == .side ? 76 : 60) }
        if urls.isEmpty || hidden { return nil }
        if isSmall { return place == .side ? Self.tab : CGSize(width: 280, height: 42) }
        if place == .side { return CGSize(width: width, height: 92 + 66 * Self.rows(min(urls.count, Self.shown + 1)) + (expanded ? 190 : 0)) }
        return CGSize(width: width, height: expanded ? 330 : 118)
    }
    var shelfSize: CGSize? {
        if place == .side {
            if shelf.isEmpty { return catching ? CGSize(width: 150, height: 150) : note != nil ? CGSize(width: width, height: 76) : nil }
            return showsFiles ? CGSize(width: width, height: 96 + 66 * min(Self.rows(shelf.count), 3) + (shelf.count > 1 ? 32 : 0)) : Self.tab
        }
        if shelf.isEmpty { return catching ? CGSize(width: 320, height: 92) : note != nil ? CGSize(width: 320, height: 52) : nil }
        return showsFiles ? CGSize(width: width, height: 132) : CGSize(width: 220, height: 36)
    }
    private static func rows(_ cards: Int) -> CGFloat { CGFloat((cards + 1) / 2) }  // two in a row on the side bar
    private static let tab = CGSize(width: 52, height: 84)  // the small side bar
    private var width: CGFloat { place == .side ? 212 : 460 }

    // Where it is (see ShelfPlace)
    @Published var place = ShelfPlace.notch
    @Published var left = false  // the side bar is at the left edge
    @Published var up = false  // the floating pill is low on the screen, so it grows upwards
    static let margin: CGFloat = 30  // around it in its window: room for the shadow
    /// The edge that stays put while the size changes.
    var anchor: Alignment { place == .side ? left ? .leading : .trailing : Alignment(horizontal: across, vertical: up ? .bottom : .top) }
    var across = HorizontalAlignment.center  // floating near the left or right of the screen: it grows towards the middle
    /// The shape's size when open, for what it shows now.
    var openSize: CGSize {
        let parts = [cutSize, shelfSize].compactMap { $0 }
        return CGSize(width: parts.map(\.width).max() ?? 280, height: notch + parts.reduce(0) { $0 + $1.height })
    }
    @Published var notchWidth: CGFloat = 190
    var size: CGSize { open ? openSize : place == .side ? CGSize(width: 0, height: 84) : CGSize(width: notch > 0 ? notchWidth : 160, height: notch) }
    var radius: CGFloat { !open ? min(10, notch / 2) : openSize.height - notch < 50 ? 18 : 24 }
}

struct CutPillView: View {
    @ObservedObject var model: PillModel
    var onExpand: (Bool) -> Void = { _ in }
    var onSmall: (Bool) -> Void = { _ in }
    var onShelf: (Bool) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var noGlass
    @Environment(\.colorSchemeContrast) private var contrast
    // Its look. Read here, so it changes on the screen while the user picks.
    @AppStorage(Choice.shelfStyle.key) private var style = Choice.shelfStyle.standard
    @AppStorage(Choice.shelfColor.key) private var color = Choice.shelfColor.standard
    @AppStorage(Choice.shelfColor2.key) private var color2 = Choice.shelfColor2.standard
    @AppStorage(Choice.shelfDirection.key) private var direction = Choice.shelfDirection.standard
    @AppStorage(Choice.shelfDark.key) private var darkness = Choice.shelfDark.standard
    @AppStorage(Choice.shelfCenter.key) private var center = Choice.shelfCenter.standard
    @AppStorage(Prefs.ownShelfKeys[0]) private var own = Prefs.ownShelfColor
    @AppStorage(Prefs.ownShelfKeys[1]) private var own2 = Prefs.ownShelfColor2

    var body: some View {
        // Square where it meets the notch or the edge of the screen.
        let r = model.radius, left = model.left ? 0 : r, right = model.place == .side && !model.left ? 0 : r
        let shape = UnevenRoundedRectangle(topLeadingRadius: model.notch > 0 ? 0 : left, bottomLeadingRadius: left,
                                           bottomTrailingRadius: right, topTrailingRadius: model.notch > 0 ? 0 : right)
        let lit = model.catching && model.over  // files above it: the edge lights up
        // The content keeps its open layout and fades; only the glass changes size. Never fade the glass: it goes flat.
        content
            .frame(width: model.openSize.width, height: model.openSize.height, alignment: .top)
            // Without a color nothing is dark behind the words: a shadow around them does it.
            .shadow(color: .black.opacity(bare ? 0.75 + 0.2 * clearness : 0), radius: 1.5).shadow(color: .black.opacity(bare ? 0.6 + 0.35 * clearness : 0), radius: 6)
            .shadow(color: .black.opacity(0.6 * clearness), radius: 9)
            .modifier(BlurFade(on: model.open))
            .frame(width: model.size.width, height: model.size.height, alignment: model.anchor)
            .clipShape(shape)
            .background { notch.clipShape(shape) }
            .background {
                surface(shape).overlay(shape.strokeBorder(accent.opacity(lit ? 0.9 : 0), lineWidth: 1.5))
                    .padding(model.notch > 0 ? .top : model.place != .side ? [] : model.left ? .leading : .trailing, -20)  // no edge along the screen's own
            }
            .background(shape.fill(.black).shadow(color: .black.opacity(model.open ? 0.35 : 0), radius: 14, y: 6)
                .overlay(shape.blendMode(.destinationOut)).compositingGroup())  // around the glass only, or it would look dirty
            // At least 0: else a window that is still small centres the taller pill, and it hangs below the notch for a moment.
            .padding(model.up ? .bottom : .top, model.place == .floating ? PillModel.margin : 0)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: model.anchor)
    }

    /// No color, in a style that can be clear.
    private var bare: Bool {
        let style = Choice.shelfStyle.valid(style)
        return style != 3 && !noGlass && contrast != .increased
            && (Choice.shelfColor.valid(color) == ShelfLook.none || style == 2 && Choice.shelfColor2.valid(color2) == ShelfLook.none)
    }
    /// How much of the blur behind the words the user took away: 0 is all of it there.
    private var clearness: Double { bare && Choice.shelfStyle.valid(style) == 0 ? 1 - Choice.shelfCenter.valid(center) : 0 }
    private var accent: Color { Color(nsColor: Theme.rgb(ShelfLook.accent(Choice.shelfColor.valid(color), own: own))) }
    private func shade(deep: Bool) -> Color { Color(nsColor: Theme.rgb(ShelfLook.shade(Choice.shelfColor.valid(color), own: own, deep: deep))) }

    /// What the shelf is made of. Glass and blur are darker behind the words, so they read over a white page or other text too;
    /// glass stays clear towards the edge, where it bends what is behind it.
    @ViewBuilder private func surface(_ shape: UnevenRoundedRectangle) -> some View {
        let edge = shape.strokeBorder(.white.opacity(0.16)), first = Choice.shelfColor.valid(color), last = Choice.shelfColor2.valid(color2)
        // A color is lighter than black, so it needs a little more of it.
        let dark = shade(deep: true).opacity(first == ShelfLook.none ? 0 : Choice.shelfDark.valid(darkness) + (first == ShelfLook.black ? 0 : 0.12))
        switch Choice.shelfStyle.valid(style) {
        case _ where contrast == .increased: shape.fill(.black).overlay(edge)
        case 2:
            let ends = [(UnitPoint.top, UnitPoint.bottom), (.leading, .trailing), (.topLeading, .bottomTrailing)][Int(Choice.shelfDirection.valid(direction))]
            let second = Color(nsColor: Theme.rgb(ShelfLook.shade(last, own: own2, deep: false))), clear = !noGlass
            // No color: the other one fades out over the blur.
            let colors = [clear && first == ShelfLook.none ? second.opacity(0) : shade(deep: false), clear && last == ShelfLook.none ? shade(deep: false).opacity(0) : second]
            shape.fill(.ultraThinMaterial).overlay(shape.fill(LinearGradient(colors: colors, startPoint: ends.0, endPoint: ends.1))).overlay(edge)
        case 3: shape.fill(shade(deep: true)).overlay(edge)
        case _ where noGlass: shape.fill(shade(deep: true)).overlay(edge)
        case 0:
            ZStack {
                Rectangle().fill(.ultraThinMaterial).mask(shape.inset(by: 9).fill(.black.opacity(1 - clearness)).blur(radius: 5))
                shape.inset(by: 6).fill(dark).blur(radius: 5)
            }
            .clipShape(shape).glassPanel(shape, clear: true)
        default: shape.fill(.ultraThinMaterial).overlay(shape.fill(dark)).overlay(edge)
        }
    }

    /// The notch's black, which melts into the shelf on every side.
    private var notch: some View {
        ZStack(alignment: .top) {
            Color.clear
            if model.notch > 0 {
                Rectangle().fill(.black).frame(width: model.notchWidth + 24, height: 2 * model.notch + 12).blur(radius: 12).offset(y: -model.notch)
                UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10).fill(.black).frame(width: model.notchWidth, height: model.notch)
            }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            if let size = model.cutSize { Group { if side { sideCut } else { cut } }.frame(height: size.height).transition(.blurFade) }
            if let size = model.shelfSize { Group { if side { sideShelf } else { shelf } }.frame(height: size.height).transition(.blurFade) }
        }
        .padding(.top, model.notch)
        .foregroundStyle(Theme.cream)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { if model.place != .notch { MoveHandle() } }  // its empty parts drag it
        .animation(Theme.motion(reduced: reduceMotion), value: model.urls)
        .animation(Theme.motion(reduced: reduceMotion), value: model.shelf)
    }

    @ViewBuilder private var shelf: some View {
        let n = model.shelf.count
        if n == 0 {
            shelfTitle.frame(maxWidth: .infinity, maxHeight: .infinity).overlay { if model.catching { dropPlace } }.transition(.blurFade)
        } else if model.showsFiles {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    shelfTitle
                    Spacer()
                    if !model.catching {
                        if n > 1 { dragAll }
                        shelfButtons
                    }
                }
                .frame(height: 34)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 8) {  // only the cards on screen are drawn, so thousands of files stay quick
                        ForEach(model.shelf, id: \.self) { shelfCard($0) }
                    }
                    .padding(.top, 8).padding(.trailing, 10)  // room for the ×
                }
                .frame(height: 66)  // a lazy row would take all the height there is
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
            .overlay { if model.catching { dropPlace } }
            .transition(.opacity)  // not blurFade: its scale leaves the row scrolled a few points
        } else {
            Button { onShelf(true) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "tray.full.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(accent)
                    Text("\(n) on the shelf").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Image(systemName: arrow(open: true)).font(.system(size: 15)).foregroundStyle(Theme.cream.opacity(0.75))
                }
                .padding(.horizontal, 16).padding(.bottom, model.notch > 0 ? 4 : 0)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .overlay { if model.place != .notch { MoveHandle { onShelf(true) } } }
            .help("Show the files on the shelf")
            .accessibilityLabel("\(n) \(n == 1 ? "item" : "items") on the shelf. Show them")
            .transition(.blurFade)
        }
    }

    private var dragAll: some View {
        Label("Drag all", systemImage: "square.stack.3d.up.fill").font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.ink).padding(.horizontal, 10).frame(maxWidth: side ? .infinity : nil).frame(height: 24)
            .background(Capsule().fill(accent))
            .overlay(DragOut(urls: model.shelf))
            .help("Drag from here to take every file out at once")
    }

    @ViewBuilder private var shelfButtons: some View {
        pillButton(arrow(open: false), "Make the shelf small") { onShelf(false) }
        pillButton("xmark.circle.fill", "Empty the shelf. The files stay where they are") { Shelf.shared.remove(model.shelf) }
    }

    private func shelfCard(_ url: URL) -> some View {
        FileCard(url: url, preview: model.previews[url], label: "Take \u{201C}\(url.lastPathComponent)\u{201D} off the shelf") { Shelf.shared.remove([url]) }
    }

    // MARK: The side bar: the same things, two cards in a row

    private var side: Bool { model.place == .side }
    private static let pair = Array(repeating: GridItem(.fixed(86), spacing: 8), count: 2)

    /// Which way it opens, or closes again.
    private func arrow(open: Bool) -> String {
        let way = side ? (model.left == open ? "right" : "left") : model.up == open ? "up" : "down"
        return "chevron.\(way).circle.fill"
    }

    @ViewBuilder private var sideShelf: some View {
        if model.shelf.isEmpty {
            Group {
                if model.catching {
                    VStack(spacing: 8) {
                        Image(systemName: model.over ? "tray.and.arrow.down.fill" : "tray.and.arrow.down").font(.system(size: 24, weight: .semibold)).morphingSymbol()
                        Text(model.over ? "Let go to\nkeep them here" : "Drop to keep").font(.system(size: 13, weight: .semibold)).multilineTextAlignment(.center)
                            .contentTransition(.identity)
                    }
                    .foregroundStyle(accent)
                } else { shelfTitle.padding(.horizontal, 16) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).overlay { if model.catching { dropPlace } }
        } else if model.showsFiles {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    shelfTitle
                    Spacer(minLength: 0)
                    if !model.catching { shelfButtons }
                }
                .frame(height: 34)
                hint(shelfHint ?? "")
                if model.shelf.count > 1 { dragAll }
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Self.pair, alignment: .leading, spacing: 8) { ForEach(model.shelf, id: \.self) { shelfCard($0) } }
                        .padding(.top, 8)  // room for the ×
                }
                .padding(.trailing, -12).frame(maxHeight: .infinity)
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
            .overlay { if model.catching { dropPlace } }
        } else {
            tab("tray.full.fill", accent, model.shelf.count, "on the shelf") { onShelf(true) }
        }
    }

    @ViewBuilder private var sideCut: some View {
        if model.moved != nil || model.moving != nil {
            HStack(spacing: 10) {
                Image(systemName: model.moved == nil ? "arrow.right.circle.fill" : "checkmark.circle.fill").font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.ink, model.moved == nil ? Theme.pending : accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    let n = model.moved ?? model.moving ?? 0
                    Text("\(model.moved == nil ? "Moving" : "Moved") \(n) \(n == 1 ? "item" : "items")\(model.moved == nil ? "\u{2026}" : "")").font(.system(size: 13, weight: .semibold))
                    if model.moved != nil, model.canUndo { Text("\u{2318}Z in Finder to undo").font(.system(size: 11)).foregroundStyle(Theme.cream.opacity(0.85)) }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
        } else if model.isSmall {
            tab("scissors", Theme.pending, model.urls.count, "cut") { onSmall(false) }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) { cutTitle; Spacer(minLength: 0); sizeButton; cancelButton }.frame(height: 30)
                hint(cutHint)
                LazyVGrid(columns: Self.pair, alignment: .leading, spacing: 8) { cutCards }.padding(.top, 8)
                if model.expanded { cutList }
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(Theme.cream.opacity(0.85)).frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28, alignment: .topLeading).allowsHitTesting(false)
    }

    /// Small: what it holds and how many. A click opens it.
    private func tab(_ symbol: String, _ color: Color, _ n: Int, _ what: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 14, weight: .bold)).foregroundStyle(color)
                Text("\(n)").font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Image(systemName: arrow(open: true)).font(.system(size: 14)).foregroundStyle(Theme.cream.opacity(0.75))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(MoveHandle(click: action))
        .help("\(n) \(what). Click to open")
        .accessibilityLabel("\(n) \(n == 1 ? "item" : "items") \(what). Show them")
    }

    private var shelfHint: String? {
        model.catching ? nil : model.note?.detail ?? (model.shelf.isEmpty ? nil : "Drag out to move \u{00B7} hold \u{2325} to copy")
    }

    private var shelfTitle: some View {
        let (icon, title) = model.catching ? model.over ? ("tray.and.arrow.down.fill", "Let go to keep them here") : ("tray.and.arrow.down", "Drop to keep")
            : model.note.map { note in
                if case .missing = note { return ("questionmark.circle.fill", note.title) }
                return ("checkmark.circle.fill", note.title)
            } ?? ("tray.full.fill", "\(model.shelf.count) on the shelf")
        let detail = side && !model.shelf.isEmpty ? nil : shelfHint  // the side bar has it below
        return HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(accent).morphingSymbol()
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(model.catching ? accent : Theme.cream)
                if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(Theme.cream.opacity(0.85)) }
            }
            .contentTransition(.identity)  // at once: two titles over each other can't be read
        }
        .allowsHitTesting(false)  // a drag by the words moves it too
    }

    private var dropPlace: some View {
        RoundedRectangle(cornerRadius: 16)
            .strokeBorder(accent, style: StrokeStyle(lineWidth: 1.5, dash: model.over ? [] : [6, 5]))
            .padding([.horizontal, .bottom], 8).padding(.top, model.notch > 0 ? 2 : 8)
            .allowsHitTesting(false)
    }

    private var cut: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let n = model.moved {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.ink, accent)
                    Text(n == 1 ? "Moved 1 item" : "Moved \(n) items").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    if model.canUndo {
                        Text("\u{2318}Z in Finder to undo").font(.system(size: 11)).foregroundStyle(Theme.cream.opacity(0.75))
                    }
                }
                .transition(.blurFade)
            } else if let n = model.moving {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.right.circle.fill").font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.ink, Theme.pending).accessibilityHidden(true)
                    Text(n == 1 ? "Moving 1 item\u{2026}" : "Moving \(n) items\u{2026}").font(.system(size: 13, weight: .semibold))
                    Spacer()
                }
                .transition(.blurFade)
            } else if model.isSmall {
                HStack(spacing: 8) {
                    cutTitle
                    Spacer()
                    sizeButton
                    cancelButton
                }
                .background(MoveHandle { onSmall(false) })
                .transition(.blurFade)
            } else {
                HStack(spacing: 8) {
                    cutTitle
                    Spacer()
                    Text(cutHint).font(.system(size: 11)).foregroundStyle(Theme.cream.opacity(0.75)).allowsHitTesting(false)
                    sizeButton
                    cancelButton
                }
                HStack(spacing: 8) { cutCards }
                .transition(.blurFade)
                if model.expanded { cutList }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var cutTitle: some View {
        HStack(spacing: 8) {
            Image(systemName: "scissors").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.pending)
            Text(model.urls.count == 1 ? "1 item cut" : "\(model.urls.count) items cut").font(.system(size: 13, weight: .semibold))
        }
        .allowsHitTesting(false)
    }

    private var cutHint: String { model.keysOn ? "\u{2318}V to move here \u{00B7} esc to cancel" : "\u{2318}V only copies now \u{00B7} \u{00D7} to cancel" }

    @ViewBuilder private var cutCards: some View {
        ForEach(model.urls.prefix(PillModel.shown), id: \.self) { url in
            FileCard(url: url, preview: model.previews[url], label: "Don\u{2019}t move \u{201C}\(url.lastPathComponent)\u{201D}", drags: false) {
                CutBoard.shared.remove(url)
            }
        }
        if model.urls.count > PillModel.shown {
            Button { onExpand(!model.expanded) } label: {
                VStack(spacing: 2) {
                    Text(model.expanded ? "Less" : "+\(model.urls.count - PillModel.shown)")
                        .font(.system(size: 13, weight: .semibold))
                    Image(systemName: model.expanded ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(Theme.cream.opacity(0.8))
                .frame(width: side ? 86 : 44, height: 58)
                .background(Theme.cream.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .background(PillTile())
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(model.expanded ? "Show less" : "Show all \(model.urls.count) cut items")
            .accessibilityLabel(model.expanded ? "Show less" : "Show all \(model.urls.count) cut items")
        }
    }

    private var cutList: some View {
        // Lazy: only the rows on screen are drawn, so thousands of files stay quick.
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(model.urls.dropFirst(PillModel.shown), id: \.self) { FileRow(url: $0) }
            }
        }
        .frame(maxHeight: .infinity)
        .background(PillTile())
        .transition(.blurFade)
    }

    private func pillButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(Theme.cream.opacity(0.75))
                .frame(width: 24, height: 24).contentShape(Circle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }

    /// Makes the pill small, or full size again.
    private var sizeButton: some View {
        pillButton(arrow(open: model.isSmall),
                   model.isSmall ? "Show the cut files" : "Make the pill small") { onSmall(!model.isSmall) }
    }

    private var cancelButton: some View { pillButton("xmark.circle.fill", "Cancel the cut") { CutBoard.shared.clear() } }
}

/// Apple's soft hand-off: content blurs, fades and settles in as the shape changes.
private struct BlurFade: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content.blur(radius: on ? 0 : 8).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.94, anchor: .top)
    }
}

extension AnyTransition {
    static let blurFade = AnyTransition.modifier(active: BlurFade(on: false), identity: BlurFade(on: true))
}

/// Dark, behind names on the glass.
private struct PillTile: View {
    var body: some View { RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.22)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.14))) }
}

/// One file in the pill: its preview, its name, and an × that takes it out.
private struct FileCard: View {
    let url: URL
    let preview: NSImage?
    let label: String  // the ×'s
    var drags = true
    let remove: () -> Void
    @StateObject private var hover = Box(false)

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: preview ?? NSWorkspace.shared.icon(forFile: url.path))
                .resizable().aspectRatio(contentMode: .fit).frame(width: 32, height: 32)
            Text(url.lastPathComponent).font(.system(size: 10)).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(Theme.cream.opacity(0.85))
        }
        .frame(width: 86, height: 58)
        .background(Theme.cream.opacity(hover.value ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 10))
        .background(PillTile())
        .overlay { if drags { DragOut(urls: [url]).help(url.lastPathComponent) } }
        .overlay(alignment: .topTrailing) {
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill").font(.system(size: 14))
                    .foregroundStyle(.white, Color(white: 0.35))
                    .frame(width: 24, height: 24).contentShape(Circle())
            }
            .buttonStyle(.plain).offset(x: 9, y: -9)
            .help(label).accessibilityLabel(label)
        }
        .onHover { hover.value = $0 }
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }
}

/// One cut file in the full list, with its own ×.
private struct FileRow: View {
    let url: URL
    @StateObject private var hover = Box(false)

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 18, height: 18)
            Text(url.lastPathComponent).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
            Spacer()
            Button { CutBoard.shared.remove(url) } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(Theme.cream.opacity(hover.value ? 1 : 0.7))
                    .frame(width: 24, height: 24).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Don\u{2019}t move \u{201C}\(url.lastPathComponent)\u{201D}")
            .accessibilityLabel("Remove \(url.lastPathComponent) from the cut")
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.cream.opacity(hover.value ? 0.1 : 0)))
        .onHover { hover.value = $0 }
    }
}
