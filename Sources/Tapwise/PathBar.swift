import AppKit
import SwiftUI
import TapwiseCore
import UniformTypeIdentifiers

/// The box under the button in Finder's toolbar: type or paste a path, or pick one of the matches below it.
/// It also opens over other apps' open and save windows, and takes them to the path.
final class PathBar: NSObject, NSWindowDelegate {
    static let shared = PathBar()
    let model = PathBarModel()
    private var panel: PathPanel?
    private var leaving: PathPanel?  // closed, and on its way back into the button
    private var settle: DispatchWorkItem?
    private var top: CGFloat = 0  // stays put while the list grows and shrinks
    private var left: CGFloat = 0
    private var opened = 0.0, clickedAway = 0.0  // when, for a second click on the button
    private var app: NSRunningApplication?  // in front when the box opened: Finder, or the one with the open or save window

    /// The button in Finder's toolbar, the right-click menu of an open or save window, or Try It in the settings.
    func show(folder: String) {
        let front = NSWorkspace.shared.frontmostApplication, inFinder = front?.bundleIdentifier == "com.apple.finder"
        if let front, !inFinder, front != .current, let picker = filePicker(of: front.processIdentifier) {
            return open(folder: folder, over: picker, of: front)
        }
        let now = ProcessInfo.processInfo.systemUptime
        if inFinder, Self.wasOpen(opened: opened, closed: panel == nil ? clickedAway : now, now: now) { return close() }
        // The button is under the pointer.
        let window = inFinder ? front.flatMap { frontWindow(of: $0.processIdentifier) } : nil
        open(folder: folder, under: NSEvent.mouseLocation, window: window?.bounds, of: front)
        if folder.isEmpty, let window { askFinder(for: window.id) } else { lookUp() }
    }

    /// Whether the button was clicked to close the box. That click has closed it already, as one anywhere else does, and
    /// Finder tells us 0.04-0.06 s later (measured). A box open for only a moment: a double-click, which is to open it.
    static func wasOpen(opened: Double, closed: Double, now: Double) -> Bool { now - closed < 0.4 && closed - opened > 0.4 }

    /// \u{2318}G in Finder or in an open or save window: the box opens at once, where the button would open it.
    func showByKey() {
        if panel != nil { return close() }  // pressed again, before the key reached the box itself
        guard let front = NSWorkspace.shared.frontmostApplication else { return }
        guard front.bundleIdentifier == "com.apple.finder" else {
            if let picker = filePicker(of: front.processIdentifier) { open(folder: "", over: picker, of: front) }
            return
        }
        let window = frontWindow(of: front.processIdentifier), screen = NSScreen.main?.visibleFrame ?? .zero
        open(folder: "", under: window.map { Self.corner(of: $0.bounds) }
            ?? NSPoint(x: screen.midX + PathBarView.width.upperBound / 2 - 40, y: screen.maxY - screen.height / 5), window: window?.bounds, of: front)
        if let window { askFinder(for: window.id) } else { lookUp() }
    }

    /// Where the button is in a Finder window. Window positions count down from the main screen's top, AppKit's up from its bottom.
    private static func corner(of window: CGRect) -> NSPoint {
        NSPoint(x: window.maxX, y: (NSScreen.screens.first?.frame.height ?? 0) - window.minY - 26)
    }

    private func open(folder: String, over picker: (folder: String?, bounds: CGRect), of app: NSRunningApplication) {
        open(folder: folder.isEmpty ? picker.folder ?? "" : folder, under: Self.corner(of: picker.bounds), window: picker.bounds, of: app)
        model.picker = true
        lookUp()
    }

    /// The button isn't told the folder in iCloud Drive, and \u{2318}G never is.
    private func askFinder(for window: Int) {
        model.reading = true  // macOS may ask whether TouchSnap may control Finder: keep the box open meanwhile
        let mine = panel
        PathOpener.tellFinder("return POSIX path of (target of Finder window id \(window) as alias)", URL(fileURLWithPath: "/")) { [self] folder in
            guard mine != nil, panel === mine else { return }
            if let folder { model.folder = folder }
            guard let folder, model.text.isEmpty else { return lookUp() }  // no folder, like Recents; or typed already
            write(folder)
            editor?.selectAll(nil)
            if let panel { Self.showEnd(in: panel) }
        }
    }

    private func open(folder: String, under mouse: NSPoint, window: CGRect?, of app: NSRunningApplication?) {
        close()
        leaving?.close()  // both show the same model
        self.app = app
        model.begin(in: folder)
        model.changed = { [weak self] in self?.lookUp() }
        let area = (NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let across = Self.across(mouse: mouse.x, window: window.map { $0.minX...$0.maxX }, screen: area.minX...area.maxX)
        top = min(max(mouse.y - 26, area.minY + PathBarView.height(rows: PathBarModel.limit, problem: true) + 8), area.maxY - 8)
        (left, model.width, model.button) = (across.x, across.width, mouse.x - across.x)
        let p = PathPanel(contentRect: .zero,
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false  // the box draws its own, so it follows the movement
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        p.appearance = Look.path.isDark ? NSAppearance(named: .darkAqua) : nil  // without a color: like the Mac
        p.title = "Go to Path"
        let content = NSHostingView(rootView: PathBarBox(model: model))
        content.sizingOptions = []  // fit() sets the window's size
        p.contentView = content
        p.delegate = self
        panel = p
        opened = ProcessInfo.processInfo.systemUptime
        AppDelegate.boxWasOpen = true
        pathBarOpen = true  // Return, Delete and ⌘V are the box's now, not the file list's
        change {}
        p.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [self] in
            Self.showEnd(in: p)  // the text field has the keyboard by then
            guard panel === p else { return }
            change { model.shown = true }
        }
    }

    /// Where the box goes from left to right: under the button, but not over the edge of Finder's window. A small window gets a smaller box.
    static func across(mouse: CGFloat, window: ClosedRange<CGFloat>?, screen: ClosedRange<CGFloat>) -> (x: CGFloat, width: CGFloat) {
        let room = window?.clamped(to: screen) ?? screen, gap: CGFloat = 10
        let width = min(PathBarView.width.upperBound, max(PathBarView.width.lowerBound, room.upperBound - room.lowerBound - 2 * gap))
        let x = max(min(mouse + 40, room.upperBound - gap) - width, room.lowerBound + gap)
        return (min(max(x, screen.lowerBound + gap), screen.upperBound - gap - width), width)
    }

    /// The end of a long path is the folder you are in.
    static func showEnd(in window: NSWindow) {
        guard let editor = window.firstResponder as? NSTextView else { return }
        editor.scrollRangeToVisible(NSRange(location: (editor.string as NSString).length, length: 0))
    }

    func close() {
        pathBarOpen = false
        model.asked += 1  // an answer still on its way is for nobody
        guard let p = panel else { return }
        panel = nil
        settle?.cancel()
        p.delegate = nil
        p.gone = true
        p.ignoresMouseEvents = true
        // The keyboard goes back to Finder now, not after the movement: only taking a window away does that.
        if p.isKeyWindow { p.orderOut(nil); p.orderFrontRegardless() }
        leaving = p
        withAnimation(Theme.motion(reduced: Self.still)) { model.shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + (Self.still ? 0.15 : 0.3)) { [weak self] in
            p.close()
            if self?.leaving === p { self?.leaving = nil }
        }
    }

    private static var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The keys are the file list's again, unless the box was opened once more meanwhile.
    func handedOver() { pathBarOpen = panel != nil }

    /// Clicked somewhere else. While a folder is being read it may be macOS asking whether TouchSnap may see it.
    /// shortcut: on a network drive that never answers, only Esc closes the box; add a time limit if that turns out common.
    func windowDidResignKey(_ note: Notification) {
        guard !model.reading else { return }
        clickedAway = ProcessInfo.processInfo.systemUptime
        close()
    }

    /// Changes what the box shows, and it moves there. Its window is big enough at once and trimmed at the end, like the shelf's.
    private func change(_ what: () -> Void) {
        guard let panel else { return what() }
        let before = panel.frame.height
        withAnimation(Theme.motion(reduced: Self.still)) { what() }
        let end = frame
        panel.setFrame(before > end.height ? NSRect(x: end.minX, y: end.maxY - before, width: end.width, height: before) : end, display: true)
        settle?.cancel()
        let w = DispatchWorkItem { [weak self, weak panel] in if let self, let panel, panel === self.panel { panel.setFrame(self.frame, display: true) } }
        settle = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }

    /// The window: the box, and the room around it.
    private var frame: NSRect {
        let m = PathBarBox.margin, h = model.height
        return NSRect(x: left - m.leading, y: top - h - m.bottom, width: model.width + m.leading + m.trailing, height: h + m.top + m.bottom)
    }

    /// What the text leads to and may still become. The disk is asked away from the main thread: a network drive can be slow.
    private func lookUp() {
        model.asked += 1
        model.reading = true
        let text = model.text, folder = model.folder, asked = model.asked, files = features.pathShows == 0
        DispatchQueue.global(qos: .userInitiated).async {
            let home = NSHomeDirectory(), target = rcFindTyped(text, home: home, in: folder)
            func list(_ text: String) -> [PathRow] {
                rcPathMatches(text, home: home, in: folder, limit: PathBarModel.limit, files: files)
                    .map { PathRow(match: $0, icon: NSWorkspace.shared.icon(forFile: $0.url.path)) }
            }
            var matches = list(text), problem: String?
            if target == nil, matches.isEmpty, let near = rcNearestFolder(text, home: home, in: folder) {
                matches = list((near.path as NSString).abbreviatingWithTildeInPath + "/")
                let name = near.path == home ? "your home folder" : "\u{201C}\(FileManager.default.displayName(atPath: near.path))\u{201D}"
                problem = (try? FileManager.default.contentsOfDirectory(atPath: near.path)) == nil ? "TouchSnap may not look in \(name)."
                    : "There is no \u{201C}\(near.missing)\u{201D} in \(name)."
            }
            // An empty list needs a reason.
            let empty = target?.folder != true || !matches.isEmpty ? nil
                : (try? FileManager.default.contentsOfDirectory(atPath: target!.url.path)) == nil ? "TouchSnap may not look in here"
                : files ? "Empty folder" : "No folders in here"
            DispatchQueue.main.async { [self, matches, problem] in
                guard asked == model.asked, let panel else { return }
                let before = model.problem
                change { model.answer(target: target, matches: matches, empty: empty, problem: problem) }
                if let problem, problem != before { Self.say(problem) }
                guard panel === self.panel, !panel.isKeyWindow else { return }
                // macOS asked and was answered: go on typing. Unless another app was opened meanwhile.
                if NSWorkspace.shared.frontmostApplication == app { panel.makeKey() } else { close() }
            }
        }
    }

    // MARK: Keys

    /// true: it was one of the box's keys.
    fileprivate func key(_ e: NSEvent) -> Bool {
        guard let editor, !editor.hasMarkedText() else { return false }  // Japanese and others pick words with these keys
        let mods = e.modifierFlags.intersection([.command, .shift, .option, .control])
        let atEnd = NSMaxRange(editor.selectedRange()) == (editor.string as NSString).length
        switch (Int64(e.keyCode), mods) {
        case (KEY_DOWN_ARROW, []): model.ready { [model] in model.move(1) }
        case (KEY_UP_ARROW, []): model.ready { [model] in model.move(-1) }
        case (KEY_PAGE_DOWN, []): model.ready { [model] in model.move(Int(features.pathRows)) }
        case (KEY_PAGE_UP, []): model.ready { [model] in model.move(-Int(features.pathRows)) }
        case (KEY_TAB, []):
            model.ready { [self] in
                guard model.matches.indices.contains(model.picked ?? 0), model.picked != nil || model.problem == nil else { return }
                write(model.matches[model.picked ?? 0].match.text)
            }
        // Into and out of folders, as in Finder's columns. Inside the text, or while it is being typed, they move the cursor.
        case (KEY_RIGHT_ARROW, []) where atEnd:
            model.ready { [self] in if let i = model.picked { goIn(i) } else { model.move(1) } }
        case (KEY_LEFT_ARROW, []) where atEnd && model.browsing: goOut()
        case (KEY_RETURN, .control), (KEY_ENTER, .control): model.ready { [self] in popUpMenu(for: model.picked) }  // macOS's own key for it
        case (KEY_RETURN, []), (KEY_ENTER, []): act(.open)
        case (KEY_RETURN, .command), (KEY_ENTER, .command): act(.second)
        case (KEY_RETURN, .shift), (KEY_ENTER, .shift): act(.third)
        default: return false
        }
        return true
    }

    private var editor: NSTextView? { panel?.firstResponder as? NSTextView }

    private func write(_ text: String) {
        if let editor { editor.insertText(text, replacementRange: NSRange(location: 0, length: (editor.string as NSString).length)) } else { model.text = text }
        model.browsing = true
    }

    /// Shows what is in a folder of the list.
    func goIn(_ i: Int) {
        guard !model.reading, model.matches.indices.contains(i), model.matches[i].match.folder else { return }
        let match = model.matches[i].match
        write(match.text)
        model.way = .trailing
        model.ready { [model] in Self.say("\(match.name), \(model.count)") }
    }

    /// Shows the folder around it, with the one it came from picked.
    func goOut() {
        model.ready { [self] in
            guard let (text, from) = model.outside else { return }
            write(text)
            model.cameFrom = from
            model.way = .leading
            model.ready { [model] in Self.say("\(FileManager.default.displayName(atPath: rcFolderAround(from.path, home: NSHomeDirectory()))), \(model.count)") }
        }
    }

    // MARK: What the buttons do

    /// The buttons in their order. For a folder: the three ways below. For a file: its app, Finder, another app.
    enum Act: Int { case open, second, third }
    enum Way: Double, CaseIterable {
        case here, tab, window
        var name: String { self == .here ? "This Window" : self == .tab ? "New Tab" : "New Window" }
    }

    /// What the user picked for Return comes first.
    static func ways(_ first: Double) -> [Way] { Way.allCases.filter { $0.rawValue == first } + Way.allCases.filter { $0.rawValue != first } }

    func act(_ what: Act) { model.ready { [self] in open(what) } }

    private func open(_ what: Act) {
        guard panel != nil else { return }  // Return pressed twice
        guard let goal = model.goal else {
            let problem = model.problem ?? (rcIsWindowsPath(model.text) ? "This is a Windows path. On a Mac it looks like /Users/you/Documents."
                : "Nothing is at this path. Check the spelling, or if it was moved.")
            change { model.problem = problem }
            model.wrong += 1
            return Self.say(problem)
        }
        close()
        if model.picker, let app { return PathOpener.inPicker(goal.url, folder: goal.folder, of: app.processIdentifier) }
        guard goal.folder else {
            switch what {
            case .open: PathOpener.open(goal.url)
            case .second: NSWorkspace.shared.activateFileViewerSelecting([goal.url])
            case .third: RightClickActions.shared.chooseApp(for: [goal.url])
            }
            return
        }
        // Tried out from the settings window: this brings Finder to the front too.
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { return PathOpener.open(goal.url) }
        switch Self.ways(features.pathReturn)[what.rawValue] {
        case .here: PathOpener.sameWindow(goal.url)
        case .tab: PathOpener.newTab(goal.url)
        case .window: PathOpener.newWindow(goal.url)
        }
    }

    /// The one button over an open or save window. A file is only selected there: opening or sending it stays the user's click.
    static func pickerTitle(folder: Bool) -> String { folder ? "Go to Folder" : "Select File" }

    /// The right-click menu: what the buttons do, then the user's own menu from Finder.
    func menu(for goal: (url: URL, folder: Bool)) -> NSMenu {
        let ways = Self.ways(features.pathReturn)
        let titles = model.picker ? [Self.pickerTitle(folder: goal.folder)] : goal.folder ? ways.map { $0 == ways[0] && $0 == .here ? "Open" : $0.name } : ["Open", "Show in Finder"]
        let first = titles.enumerated().map { n, title in
            let item = NSMenuItem(title: title, action: #selector(menuAct(_:)), keyEquivalent: "")
            item.target = self
            item.tag = n
            return item
        }
        return CloudMenu.shared.boxMenu(for: URL(fileURLWithPath: goal.url.path, isDirectory: goal.folder), first: first)
    }

    /// At the pointer; from the keyboard below the path. nil: for the path in the box.
    func popUpMenu(for i: Int?, at point: NSPoint? = nil) {
        guard !model.reading else { return }  // the list is about to change
        if let i { model.picked = i }
        guard let goal = model.goal, panel != nil else { return }
        CloudMenu.shared.popUp(menu(for: goal), at: point ?? NSPoint(x: left + 60, y: top - 64))
    }

    @objc private func menuAct(_ item: NSMenuItem) { if let what = Act(rawValue: item.tag) { act(what) } }

    /// Says what a click in that menu did, when the box stays open.
    func done(_ what: String) {
        guard panel != nil else { return }
        model.note = what
        Self.say(what)
    }

    /// The apps for "Open in": those macOS knows for the file; for a folder those on the Right-Click Menu page.
    func openInMenu() { model.ready { [self] in popUpApps() } }

    private func popUpApps() {
        guard let goal = model.goal, panel != nil else { return }
        let check = RCOpenCheck()
        let apps = goal.folder ? RCStore.load().apps.filter { rcIsFolder($0.path) && (!$0.smart || check.canOpen($0, kinds: [RCOpenCheck.folder])) }.map { URL(fileURLWithPath: $0.path) }
            : RCOpenCheck.withoutCopies(NSWorkspace.shared.urlsForApplications(toOpen: goal.url))
        let menu = NSMenu()
        for app in apps {
            let i = menu.addItem(withTitle: (FileManager.default.displayName(atPath: app.path) as NSString).deletingPathExtension, action: #selector(openIn(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = [goal.url, app]
            i.image = NSWorkspace.shared.icon(forFile: app.path)
            i.image?.size = NSSize(width: 16, height: 16)
        }
        if !apps.isEmpty { menu.addItem(.separator()) }
        let choose = menu.addItem(withTitle: "Choose App\u{2026}", action: #selector(chooseApp), keyEquivalent: "")
        choose.target = self
        menu.popUp(positioning: nil, at: NSPoint(x: left + model.width - 104, y: top - model.height + 44), in: nil)  // under the button
    }

    @objc private func openIn(_ item: NSMenuItem) {
        guard let urls = item.representedObject as? [URL], urls.count == 2 else { return }
        close()
        PathOpener.open(urls[0], with: urls[1])
    }

    @objc private func chooseApp() {
        guard let goal = model.goal else { return }
        close()
        RightClickActions.shared.chooseApp(for: [goal.url])
    }

    /// For VoiceOver.
    fileprivate static func say(_ text: String) {
        guard let w = NSApp?.keyWindow else { return }
        NSAccessibility.post(element: w, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

/// Opens what was typed. Only Finder itself can change the folder of its window, and macOS asks the user once
/// whether TouchSnap may tell it to; without that, a folder opens in a new window.
enum PathOpener {
    /// Like on Windows: in the window the button is in.
    static func sameWindow(_ url: URL) {
        tellFinder("set target of \(front.map { "Finder window id \($0)" } ?? "front Finder window") to f", url) { if $0 == nil { open(url) } }
    }

    /// Finder's window or tab in front.
    private static var front: Int? {
        NSWorkspace.shared.frontmostApplication.flatMap { $0.bundleIdentifier == "com.apple.finder" ? frontWindow(of: $0.processIdentifier)?.id : nil }
    }

    static func newWindow(_ url: URL) {
        tellFinder("make new Finder window to f", url) { if $0 == nil { open(url) } }
    }

    /// Finder can't be told to open a tab, so this presses its ⌘T and then gives the new tab its folder.
    static func newTab(_ url: URL) {
        tellFinder("return id of front Finder window", url) {  // so macOS asks for permission before there is a tab
            guard $0 != nil, let old = front else { return open(url) }
            RightClickActions.press(currentKeycode(of: "t") ?? 17, .maskCommand)
            waitForTab(after: old, tries: 20, url)
        }
    }

    /// Each tab counts as a window. Two seconds without a new one: Finder didn't open it.
    private static func waitForTab(after old: Int, tries: Int, _ url: URL) {
        if let new = front, new != old { return tellFinder("set target of Finder window id \(new) to f", url) { if $0 == nil { open(url) } } }
        guard tries > 0 else { return open(url) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { waitForTab(after: old, tries: tries - 1, url) }
    }

    /// Takes an open or save window to the path: only macOS's own Go to Folder box (\u{21E7}\u{2318}G) can, so this types it there.
    static func inPicker(_ url: URL, folder: Bool, of pid: pid_t) {
        pathBarOpen = true  // Return is not to open the folder in the list, as it does there otherwise
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {  // the window has the keyboard again
            let g = currentKeycode(of: "g") ?? KEY_G
            DispatchQueue.global(qos: .userInitiated).async {
                // Typed anywhere else, the path could be sent in a chat or become a file's name: any doubt types nothing.
                let inFront = { NSWorkspace.shared.frontmostApplication?.processIdentifier == pid }
                var there = false
                if inFront(), let before = focusedElement(of: pid) {
                    RightClickActions.press(g, [.maskCommand, .maskShift])
                    there = waitForTextField(in: pid, after: before)
                }
                let left = !inFront()  // to another app meanwhile: no message there either
                if there, !left {
                    RightClickActions.type(url.path + (folder && url.path != "/" ? "/" : ""))
                    RightClickActions.press(KEY_RETURN, [])
                    Thread.sleep(forTimeInterval: 0.3)  // the keys are still on their way
                }
                DispatchQueue.main.async {
                    PathBar.shared.handedOver()
                    if !there, !left { RightClickActions.alert("Couldn\u{2019}t go to \u{201C}\(url.lastPathComponent)\u{201D}", "This window did not take the path. Press \u{21E7}\u{2318}G in it to type one yourself.") }
                }
            }
        }
    }

    /// Runs `script` in Finder, with the folder as `f`, then `done` on the main thread with what it returned, or nil when it failed.
    static func tellFinder(_ script: String, _ url: URL, done: @escaping (String?) -> Void) {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "on run argv\nset f to POSIX file (item 1 of argv) as alias\ntell application \"Finder\"\n\(script)\nend tell\nend run", url.path]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { p in
            let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { done(p.terminationStatus == 0 ? said : nil) }
        }
        if (try? p.run()) == nil { done(nil) }
    }

    static func open(_ url: URL, with app: URL? = nil) {
        let done: (NSRunningApplication?, Error?) -> Void = { _, error in
            guard let error else { return }
            DispatchQueue.main.async { RightClickActions.alert("Couldn\u{2019}t open \u{201C}\(url.lastPathComponent)\u{201D}", error.localizedDescription) }
        }
        let how = NSWorkspace.OpenConfiguration()
        // A terminal would run a script instead of showing it: it gets the folder.
        if let app { NSWorkspace.shared.open(RightClickActions.isTerminal(app) ? rcFoldersOnly([url]) : [url], withApplicationAt: app, configuration: how, completionHandler: done) }
        else { NSWorkspace.shared.open(url, configuration: how, completionHandler: done) }
    }
}

struct PathRow {
    let match: RCPathMatch
    let icon: NSImage
    var folder: String { rcFolderAround(match.url.standardizedFileURL.path, home: NSHomeDirectory()) }  // the one it is in
    var spoken: String { match.name + (match.folder ? ", folder" : "") }
}

final class PathBarModel: ObservableObject {
    /// shortcut: a folder with more shows its first 1,000 and says so; read them in parts if people need to scroll further.
    static let limit = 1000
    @Published var text = "" { didSet { if text != oldValue { picked = nil; way = nil; whenRead = []; browsing = false; cameFrom = nil; changed() } } }
    @Published var matches: [PathRow] = []
    private(set) var list = 0  // a new list starts at its top
    private(set) var mixed = false  // the matches are in different folders
    @Published var picked: Int? { didSet { note = nil } }  // the match the buttons act on; nil: the text itself
    private(set) var empty: String?  // why the list is empty
    @Published var note: String?  // what a click in the right-click menu did
    var browsing = false  // the text was put there by the box, not typed: ← goes out of the folder
    var cameFrom: URL?  // the folder just left, picked again in the list around it
    @Published var target: (url: URL, folder: Bool)?  // what the text itself leads to
    @Published var problem: String?  // why the text leads nowhere; stays until the next answer, so the box doesn't jump while typing
    var folder = ""
    @Published var picker = false  // over an open or save window
    @Published var shown = false  // grown out of its button
    @Published var way: Edge?  // where the next list comes from: out of a folder, or into one
    @Published var wrong = 0  // each one shakes the path
    var width: CGFloat = 0, button: CGFloat = 0  // the box's, and where in it the button is
    var height: CGFloat { PathBarView.height(rows: matches.count, problem: problem != nil) }
    var changed: () -> Void = {}
    var asked = 0  // only the answer to the last question counts
    var reading = false
    private var whenRead: [() -> Void] = []

    var goal: (url: URL, folder: Bool)? {
        if let picked, matches.indices.contains(picked) { return (matches[picked].match.url, matches[picked].match.folder) }
        return target
    }

    func begin(in folder: String) {
        changed = {}
        self.folder = folder
        text = folder
        matches = []
        picked = nil
        target = nil
        problem = nil
        browsing = true
        picker = false
        shown = false
        way = nil
        reading = false
        whenRead = []
    }

    /// Runs `what` on the answer to the text as it is now: the one before it may still be in the list.
    func ready(_ what: @escaping () -> Void) { if reading { whenRead.append(what) } else { what() } }

    func answer(target: (url: URL, folder: Bool)?, matches: [PathRow], empty: String? = nil, problem: String? = nil) {
        self.target = target
        self.problem = problem
        self.empty = empty
        list += 1
        mixed = Set(matches.map(\.folder)).count > 1
        self.matches = matches
        picked = cameFrom.flatMap { from in matches.firstIndex { $0.match.url.standardizedFileURL.path == from.path } }
            ?? (target == nil && problem == nil && !matches.isEmpty ? 0 : nil)  // the text leads nowhere yet: Return opens the best match
        reading = false
        let waiting = whenRead
        whenRead = []
        waiting.forEach(ready)  // Tab changes the text: what came after it waits again
    }

    /// The folder around the one the list shows, as text for the box, and the one it leaves. nil: there is none.
    var outside: (text: String, from: URL)? {
        let home = NSHomeDirectory()
        guard let goal, let from = target?.folder == true ? target?.url.standardizedFileURL
            : URL(fileURLWithPath: rcFolderAround(goal.url.standardizedFileURL.path, home: home), isDirectory: true), from.path != "/" else { return nil }
        let up = rcFolderAround(from.path, home: home)
        let path = text.hasPrefix("~") && (up == home || up.hasPrefix(home + "/")) ? "~" + up.dropFirst(home.count) : up
        return (path.hasSuffix("/") ? path : path + "/", from)
    }

    /// Up and down. Above the first match is the text itself, when it leads somewhere.
    func move(_ step: Int) {
        guard !matches.isEmpty else { return }
        browsing = true
        let i = (picked ?? -1) + step
        picked = i < 0 ? (target == nil ? 0 : nil) : min(i, matches.count - 1)
        if let picked { PathBar.say("\(matches[picked].spoken), \(picked + 1) of \(matches.count)") }
    }

    /// How much there is, or why there is nothing.
    var count: String {
        matches.isEmpty ? empty ?? "" : matches.count >= Self.limit ? "First 1,000. Type for more." : matches.count == 1 ? "1 item" : "\(matches.count) items"
    }
}

/// Takes the keyboard while Finder stays in front, like Spotlight.
private final class PathPanel: NSPanel {
    var gone = false  // only still moving away
    override var canBecomeKey: Bool { !gone }

    override func cancelOperation(_ sender: Any?) { PathBar.shared.close() }

    override func sendEvent(_ e: NSEvent) {
        if e.type == .keyDown, PathBar.shared.key(e) { return }
        super.sendEvent(e)
    }

    /// TouchSnap has no Edit menu, which is where these keys come from.
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if PathBar.shared.key(e) || super.performKeyEquivalent(with: e) { return true }
        let letter = e.characters(byApplyingModifiers: .command) ?? ""  // with \u{2318}: Latin letters on an Urdu keyboard too
        let actions = ["x": #selector(NSText.cut(_:)), "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)),
                       "a": #selector(NSText.selectAll(_:)), "z": Selector(("undo:"))]
        guard e.modifierFlags.intersection([.command, .shift, .option, .control]) == .command else { return false }
        if letter == "g" {
            if !e.isARepeat { PathBar.shared.close() }  // still held from opening it
            return true
        }
        guard let action = actions[letter] else { return false }
        return NSApp.sendAction(action, to: nil, from: self)
    }
}

/// The box in its window: grows out of the button in Finder, as the shelf does out of the notch, and goes back into it.
struct PathBarBox: View {
    static let margin = EdgeInsets(top: 12, leading: 30, bottom: 34, trailing: 30)  // room for the shadow, and none over the button
    private static let bud = CGSize(width: 40, height: 26)
    @ObservedObject var model: PathBarModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let look = LookStyle(.path, plain: Theme.page)

    var body: some View {
        let full = model.shown || reduceMotion  // Reduce Motion: only the words fade
        let shape = RoundedRectangle(cornerRadius: full ? 28 : Self.bud.height / 2)
        // The words stay where they are; only the glass changes size. Never fade the glass: it goes flat.
        PathBarView(model: model)
            .frame(width: model.width, height: model.height)
            .modifier(BlurFade(on: model.shown))
            .mask(alignment: .topLeading) { grown(shape, full) }
            .background(alignment: .topLeading) { grown(LookGlass(look: look, shape: shape), full) }
            .background(alignment: .topLeading) {
                grown(shape.fill(.black).shadow(color: .black.opacity(0.3), radius: 14, y: 8).overlay(shape.blendMode(.destinationOut)).compositingGroup(), full)
            }
            .padding(Self.margin)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
    }

    private func grown(_ part: some View, _ full: Bool) -> some View {
        let bud = Self.bud
        return part.frame(width: full ? model.width : bud.width, height: full ? model.height : bud.height)
            .offset(x: full ? 0 : min(max(model.button - bud.width / 2, 0), model.width - bud.width), y: full ? 0 : -Self.margin.top)
    }
}

/// Into a folder and out of it, the lists turn like pages. While typing they change at once: there is no time to look at more.
/// It asks the model itself: a view on its way out keeps the transition it came with.
private struct Turn: ViewModifier {
    let model: PathBarModel, comes: Bool, away: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        let way = reduceMotion ? nil : model.way
        content.offset(x: away && way != nil ? (way == .trailing) == comes ? model.width : -model.width : 0).opacity(away ? 0 : 1)
            .transaction { if way == nil { $0.animation = nil } }
    }
}

/// Shakes its head, as macOS does at a wrong password.
private struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: 6 * sin(animatableData * 6 * .pi), y: 0)) }
}

struct PathBarView: View {
    static let width: ClosedRange<CGFloat> = 480...560, row: CGFloat = 28
    /// Half a row at the end says there is more to scroll to.
    static func listHeight(_ rows: Int) -> CGFloat { min(CGFloat(rows), features.pathRows) * row }
    static func height(rows: Int, problem: Bool) -> CGFloat { 144 + (rows > 0 ? listHeight(rows) + 21 : 0) + (problem ? 26 : 0) }

    @ObservedObject var model: PathBarModel
    var live = true  // false: the picture of it in the settings
    @FocusState private var typing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Choice.pathReturn.key) private var first = 0.0
    private let look = LookStyle(.path, plain: Theme.page)
    /// The look's own bright one is for its dark colors.
    private var accent: Color { look.dark ? look.accent : Theme.green }
    private var quiet: Color { look.dark ? .primary.opacity(0.75) : Theme.quiet }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button { PathBar.shared.goOut() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
                        .frame(width: 26, height: 26).background(.primary.opacity(0.1), in: Circle()).contentShape(Circle())
                }
                .buttonStyle(PressStyle()).disabled(model.outside == nil).opacity(model.outside == nil ? 0.5 : 1)
                .help("Go out to the folder around this one (\u{2190})").accessibilityLabel("Go out to the folder around this one")
                if live {
                    TextField("Type or paste a path", text: $model.text)
                        .textFieldStyle(.plain).font(.system(size: 15)).focused($typing)
                        .accessibilityLabel("Path")
                } else {
                    Text(model.text).font(.system(size: 15))
                    Spacer()
                }
            }
            .modifier(lift)
            .padding(.leading, 6).padding(.trailing, 12).frame(height: 38)
            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            .modifier(Shake(animatableData: CGFloat(model.wrong))).animation(reduceMotion ? nil : .linear(duration: 0.35), value: model.wrong)
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(Theme.amber)
                    .lineLimit(1).truncationMode(.middle).frame(height: 16).padding(.horizontal, 10).modifier(lift)
            }
            if !model.matches.isEmpty {
                ZStack { rows(model.matches).id(model.list).transition(turn) }
                    .frame(height: Self.listHeight(model.matches.count), alignment: .top).clipped()
                Rectangle().fill(.primary.opacity(0.14)).frame(height: 1)
            }
            HStack(spacing: 6) {
                if model.picker {
                    button(PathBar.pickerTitle(folder: model.goal?.folder != false), "\u{21A9}", .open, main: true)
                } else if model.goal?.folder == false {
                    button("Open", "\u{21A9}", .open, main: true)
                    button("Show in Finder", "\u{2318}\u{21A9}", .second)
                } else {
                    let ways = PathBar.ways(Choice.pathReturn.valid(first))
                    button(ways[0] == .here ? "Open" : ways[0].name, "\u{21A9}", .open, main: true)
                    button(ways[1].name, "\u{2318}\u{21A9}", .second)
                    button(ways[2].name, "\u{21E7}\u{21A9}", .third)
                }
                Spacer()
                if !model.picker {
                    Button { PathBar.shared.openInMenu() } label: { label("Open in", Text(Image(systemName: "chevron.down")).font(.caption.weight(.semibold))) }.buttonStyle(PressStyle())
                }
            }
            .disabled(model.goal == nil).opacity(model.goal == nil ? 0.7 : 1)
            HStack(spacing: 16) {
                if let note = model.note {
                    Label(note, systemImage: "checkmark")
                } else {
                    if !model.matches.isEmpty { hint("\u{2191}\u{2193}", "Choose"); hint("\u{2190}\u{2192}", "Out, in") }
                    else if model.outside != nil { hint("\u{2190}", "Out") }
                    hint("esc", "Close")
                    Spacer()
                    Text(model.count).foregroundStyle(quiet).contentTransition(.numericText())
                }
            }
            .font(.callout).lineLimit(1).frame(height: 16).padding(.horizontal, 10).modifier(lift).together()
        }
        .foregroundStyle(.primary)
        .padding(22)
        .frame(minWidth: Self.width.lowerBound, maxWidth: Self.width.upperBound)
        .frame(height: Self.height(rows: model.matches.count, problem: model.problem != nil), alignment: .top)
        // Finder's own words are right behind these: frosted up to the edge.
        .background { if !live { LookGlass(look: look, shape: RoundedRectangle(cornerRadius: 28)) } }
        .onAppear { typing = live }
    }

    private var turn: AnyTransition {
        .asymmetric(insertion: .modifier(active: Turn(model: model, comes: true, away: true), identity: Turn(model: model, comes: true, away: false)),
                    removal: .modifier(active: Turn(model: model, comes: false, away: true), identity: Turn(model: model, comes: false, away: false)))
    }

    private var glide: Animation? { reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 1) }

    /// `all`, not the model's: a list on its way out still shows its own.
    private func rows(_ all: [PathRow]) -> some View {
        ScrollViewReader { list in
            ScrollView {
                LazyVStack(spacing: 0) { ForEach(all.indices, id: \.self) { line($0, all) } }
                    .background(alignment: .top) {  // one mark, which glides from row to row
                        RoundedRectangle(cornerRadius: 8).fill(accent.opacity(model.picked == nil ? 0 : 0.2)).frame(height: Self.row)
                            .offset(y: CGFloat(model.picked ?? 0) * Self.row).animation(glide, value: model.picked)
                    }
            }
            .onChange(of: model.picked) { i in if let i { withAnimation(glide) { list.scrollTo(i) } } }  // the arrow keys
            .onAppear { if let i = model.picked { list.scrollTo(i, anchor: .center) } }  // the folder ← came out of
        }
    }

    private var lift: Lift { Lift(by: look.clear ? 1 : 0, color: look.plain) }

    /// Click picks it, double-click opens it, as in Finder.
    private func line(_ i: Int, _ all: [PathRow]) -> some View {
        let m = all[i], picked = model.picked == i
        return HStack(spacing: 10) {
            Image(nsImage: m.icon).resizable().frame(width: 18, height: 18)
            Text(m.match.name).font(.system(size: 14)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 12)
            if model.mixed {  // else it is the folder in the box
                Text((m.folder as NSString).abbreviatingWithTildeInPath)
                    .font(.callout).foregroundStyle(quiet).lineLimit(1).truncationMode(.head)
            }
            if m.match.folder {
                Button { PathBar.shared.goIn(i) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(quiet)
                        .frame(width: 32, height: Self.row).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Show what is in it (\u{2192})")
            }
        }
        .modifier(lift)
        .padding(.leading, 10).padding(.trailing, m.match.folder ? 0 : 10).frame(height: Self.row)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !model.reading else { return }  // the list is about to change
            model.picked = i
            model.browsing = true
            if NSApp.currentEvent?.clickCount == 2 { PathBar.shared.act(.open) }
        }
        .overlay { if live { RightClick { PathBar.shared.popUpMenu(for: i, at: NSEvent.mouseLocation) } } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(m.spoken).accessibilityValue("\(i + 1) of \(all.count)")
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { if live, !model.reading { model.picked = i } }
        .accessibilityAction(named: m.match.folder ? "Show what is in it" : "Open") { if m.match.folder { PathBar.shared.goIn(i) } else { model.picked = i; PathBar.shared.act(.open) } }
        .accessibilityAction(.showMenu) { if live { PathBar.shared.popUpMenu(for: i) } }
    }

    private func hint(_ key: String, _ does: String) -> some View {
        HStack(spacing: 5) {
            Text(key).fontWeight(.semibold)
            Text(does).foregroundStyle(quiet)
        }
        .accessibilityElement(children: .combine)
    }

    private func button(_ title: String, _ key: String, _ act: PathBar.Act, main: Bool = false) -> some View {
        Button { PathBar.shared.act(act) } label: { label(title, Text(key), main: main) }.buttonStyle(PressStyle()).accessibilityLabel(title)
    }

    private func label(_ title: String, _ key: Text, main: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(title)
            key.opacity(0.85)
        }
        .font(.callout.weight(.medium)).lineLimit(1).fixedSize().modifier(Lift(by: look.clear && !main ? 1 : 0, color: look.plain)).padding(.horizontal, 12).frame(height: 26)
        .foregroundStyle(!main ? .primary : look.dark ? Theme.ink : .white)
        .background(!main ? .primary.opacity(0.1) : look.dark ? look.accent : Theme.fill, in: Capsule()).contentShape(Capsule())
    }
}

/// Words over clear glass: the clearer the user makes it, the more of the box's own color right behind them. On the words, not on what is around them, or it smudges.
private struct Lift: ViewModifier {
    let by: Double, color: Color
    func body(content: Content) -> some View {
        content.shadow(color: color.opacity(0.9 * by), radius: 1.5).shadow(color: color.opacity(0.7 * by), radius: 5)
    }
}

/// Catches a right-click or Control-click; every other click goes to what is under it.
private struct RightClick: NSViewRepresentable {
    let show: () -> Void

    final class Catcher: NSView {
        var show: () -> Void = {}
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let e = NSApp.currentEvent, e.type == .rightMouseDown || e.type == .leftMouseDown && e.modifierFlags.contains(.control) else { return nil }
            return super.hitTest(point)
        }
        /// Asked for by both kinds of click. The box shows the menu itself, after picking the row.
        override func menu(for event: NSEvent) -> NSMenu? {
            show()
            return nil
        }
        override func mouseDown(with event: NSEvent) {}
    }

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.show = show }
}

struct GoToPathPage: View {
    let openMenuPage: () -> Void
    @StateObject private var on = Box(true)

    var body: some View {
        PageScaffold(page: .goToPath,
                     summary: "Got a path? Paste it, press Return, and the folder or file opens. Like the address bar in Windows Explorer.",
                     tips: ["Click the Go to Path button in Finder\u{2019}s toolbar, or press \u{2318}G in Finder.",
                            "In another app\u{2019}s upload or save window, press \u{2318}G too, or right-click and choose Go to Path. Return goes to the folder, or selects the file for you.",
                            "Paste a path, or start typing. Matching folders and files show below. If a path is wrong, the box says which part.",
                            "\u{2191} and \u{2193} choose one, Return opens it.",
                            "\u{2192} or the arrow beside a folder shows what is in it. \u{2190} goes back out.",
                            "Right-click one (or press \u{2303}Return) for your own menu: Copy Path, Cut, New File and more.",
                            "Open in shows your other apps. Esc closes the box. So does the button, or \u{2318}G, a second time."]) {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: SettingsPage.goToPath.symbol).font(.title3).frame(width: 40, height: 40)
                        .background(Color.primary.opacity(0.08), in: Circle()).accessibilityHidden(true)
                    RowText("Click this button in Finder\u{2019}s toolbar", "At the right end of every Finder window. Or press \u{2318}G.")
                    Spacer()
                    Button("Try It") { PathBar.shared.show(folder: NSHomeDirectory()) }.mainButton()
                }
                .padding(.vertical, 2)
                if !on.value {
                    HStack {
                        Text("The button is hidden now. It comes with the Right-Click Menu, which is off.").foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Right-Click Menu", action: openMenuPage)
                    }
                }
            } footer: {
                Text("No button, or don\u{2019}t want it? In Finder, choose View \u{203A} Customize Toolbar\u{2026} and drag Go to Path in or out.")
                    .font(.callout).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            }
            Section("Customize") { FeatureRow(Prefs.pathKey); ForEach(Choice.path, id: \.key) { ChoiceRow($0) } }
            LookSections(look: .path, name: "box", standard: "Frosted Glass") { PathBarPreview() }
        }
        .onAppear {
            // Asks another program: not on the main thread.
            DispatchQueue.global(qos: .userInitiated).async { let now = RCExtension.isOn == true; DispatchQueue.main.async { on.value = now } }
        }
    }
}

/// The real box with made-up files. Only to look at.
private struct PathBarPreview: View {
    private let look = LookStyle(.path)
    @StateObject private var model: PathBarModel = {
        let m = PathBarModel()
        m.begin(in: "~/Documents/")
        m.answer(target: nil, matches: [("Invoices", UTType.folder), ("Trip", .folder), ("Notes.txt", .plainText)].map { name, type in
            PathRow(match: RCPathMatch(url: URL(fileURLWithPath: "/" + name), folder: type == .folder, text: name), icon: NSWorkspace.shared.icon(for: type))
        })
        return m
    }()

    var body: some View {
        // Without a color the box follows the Mac, also when this window has a dark color.
        let dark = look.dark || NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        PathBarView(model: model, live: false).frame(width: 480).environment(\.colorScheme, dark ? .dark : .light).lookPreview("How the path box looks now")
    }
}
