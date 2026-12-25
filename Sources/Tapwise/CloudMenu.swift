import AppKit
import TapwiseCore
import os

private let cloudLog = Logger(subsystem: "io.github.usmannoor90.Tapwise", category: "finder")
/// Marks the right-click handed back to Finder, so it isn't caught again.
private let HANDED_BACK: Int64 = 0x1E57AB

/// The right-click menu in iCloud Drive, where macOS leaves the Finder
/// extension's items out: catches right-clicks there and shows the same items,
/// with Finder's own menu one click away. Every other right-click passes untouched.
final class CloudMenu: NSObject, RCMenuHandler {
    static let shared = CloudMenu()
    private var port: CFMachPort?
    // Tap thread only.
    private var swallowing = false
    // Set on the main thread, read by the tap.
    private var menuOpen = false
    private var enabled = false
    // Main thread only: what the open menu acts on.
    private var folder: URL?
    private var selected: [URL] = []
    private var point = CGPoint.zero
    private var settings = RCSettings.default
    private let openCheck = RCOpenCheck()
    private let home = FileManager.default.homeDirectoryForCurrentUser.path

    /// Its own event tap, so the wait for Finder's answer can never delay typing
    /// or taps. Tries again until the Accessibility permission is there.
    func start() {
        Engine.shared.trustLost = { [weak self] in DispatchQueue.main.async { self?.stop() } }
        DistributedNotificationCenter.default().addObserver(forName: .init(RCNames.settingsChanged), object: nil, queue: .main) { [weak self] _ in
            self?.enabled = RCStore.load().enabled
        }
        openTap()
    }

    /// The permission is gone or macOS turned the tap off: close it, and try again later. Main thread.
    private func stop() {
        guard let port else { return }
        CFMachPortInvalidate(port)
        self.port = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.openTap() }
    }

    private func openTap() {
        let mask = [CGEventType.rightMouseDown, .rightMouseUp, .rightMouseDragged].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        let callback: CGEventTapCallBack = { _, type, event, me in
            Unmanaged<CloudMenu>.fromOpaque(me!).takeUnretainedValue().passes(type, event) ? Unmanaged.passUnretained(event) : nil
        }
        guard SetupCheck.accessibilityGranted,
              let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque())
        else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.openTap() }
            return
        }
        self.port = port
        enabled = RCStore.load().enabled
        let t = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
            CFRunLoopRun()
        }
        t.qualityOfService = .userInteractive
        t.start()
    }

    /// The tap callback: false drops the event.
    private func passes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            swallowing = false
            // Not switched back on here: without the permission that could block right-clicks everywhere.
            Engine.shared.recheckTrust()
            DispatchQueue.main.async { self.stop() }
            return true
        }
        if event.getIntegerValueField(.eventSourceUserData) == HANDED_BACK { return true }
        guard type == .rightMouseDown else {
            defer { if type == .rightMouseUp { swallowing = false } }
            return !swallowing
        }
        swallowing = false
        // With a key held (⌥ changes Finder's items) the click is Finder's.
        guard enabled, !menuOpen, event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift]).isEmpty,
              let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == "com.apple.finder",
              let spot = finderSpot(at: event.location, finder: front.processIdentifier, home: home) else { return true }
        swallowing = true
        menuOpen = true
        let p = event.location
        DispatchQueue.main.async { self.show(spot, at: p) }
        return false
    }

    private func show(_ spot: FinderSpot, at p: CGPoint) {
        point = p
        guard let menu = menu(for: spot.selected, in: spot.folder) else {
            menuOpen = false
            return finderMenu(nil)  // nothing to show here
        }
        spot.select()
        menu.addItem(.separator())
        let i = NSMenuItem(title: "Finder Menu\u{2026}", action: #selector(finderMenu(_:)), keyEquivalent: "")
        i.target = self
        menu.addItem(i)
        cloudLog.debug("own menu in iCloud Drive")
        // Event positions count down from the main screen's top, AppKit's up from its bottom.
        // 2 points aside, or the first item (New File) is under the pointer and opens its submenu.
        menu.popUp(positioning: nil, at: NSPoint(x: p.x + 2, y: (NSScreen.screens.first?.frame.height ?? 0) - p.y), in: nil)
        menuOpen = false
    }

    private func menu(for selected: [URL], in folder: URL) -> NSMenu? {
        self.folder = folder
        self.selected = selected
        settings = RCStore.load()
        openCheck.clear()  // apps may have been installed or removed since
        let menu = rcBuildMenu(settings, selected: selected, cutCount: CutBoard.shared.items.count,
                               showingHidden: RightClickActions.shared.showingHidden, openCheck: openCheck, target: self)
        if selected.contains(where: { rcIsCloudAppFolder($0.path, home: home) }) {
            menu?.items.removeAll { $0.action == #selector(RCMenuHandler.cut(_:)) }
        }
        return menu
    }

    /// The same items for a row in the path box, below the box's own (`first`).
    func boxMenu(for url: URL, first: [NSMenuItem]) -> NSMenu {
        let all = NSMenu(), own = menu(for: [url], in: url.deletingLastPathComponent())
        first.forEach(all.addItem)
        // Hidden files are switched in Finder's window, not for a row here.
        let items = (own?.items ?? []).filter { $0.action != #selector(RCMenuHandler.hiddenFiles(_:)) }
        if !items.isEmpty { all.addItem(.separator()) }
        for i in items {
            own?.removeItem(i)
            all.addItem(i)
        }
        return all
    }

    func popUp(_ menu: NSMenu, at point: NSPoint) {
        menuOpen = true
        menu.popUp(positioning: nil, at: point, in: nil)
        menuOpen = false
    }

    /// Gives Finder the right-click that was caught, once our menu is gone.
    @objc func finderMenu(_ sender: AnyObject?) {
        let p = point
        DispatchQueue.main.async {
            for type in [CGEventType.rightMouseDown, .rightMouseUp] {
                let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .right)
                e?.setIntegerValueField(.eventSourceUserData, value: HANDED_BACK)
                e?.post(tap: .cghidEventTap)
            }
        }
    }

    // MARK: Menu items

    private func send(_ action: RCAction, target: URL?, items: [URL] = [], option: String? = nil) {
        guard let target else { return }
        PathBar.shared.close()  // when the click came from its menu
        RightClickActions.shared.handle(RCRequest(action: action, target: target.path, items: items.map(\.path), option: option))
    }
    private var createTarget: URL? { rcCreateTarget(selected: selected, folder: folder) }

    func newFile(_ sender: AnyObject?) {
        guard let tag = (sender as? NSMenuItem)?.tag, let option = rcNewFileOption(tag: tag, settings) else { return }
        send(.newFile, target: createTarget, option: option)
    }
    func newFolder(_ sender: AnyObject?) { send(.newFolder, target: createTarget) }
    func paste(_ sender: AnyObject?) { send(.paste, target: createTarget) }
    func cut(_ sender: AnyObject?) { send(.cut, target: folder, items: selected) }
    func hiddenFiles(_ sender: AnyObject?) { send(.hiddenFiles, target: folder) }
    func chooseApp(_ sender: AnyObject?) { send(.openIn, target: folder, items: selected, option: RCNames.chooseApp) }
    func openIn(_ sender: AnyObject?) {
        guard let tag = (sender as? NSMenuItem)?.tag, settings.apps.indices.contains(tag) else { return }
        send(.openIn, target: folder, items: selected, option: settings.apps[tag].id)
    }
    func copyPath(_ sender: AnyObject?) {
        rcCopyPaths(selected.isEmpty ? [folder].compactMap { $0 } : selected, windows: NSEvent.modifierFlags.contains(.option))
        PathBar.shared.done("Path copied")
    }
    func copyName(_ sender: AnyObject?) {
        // An app's folder is called "Documents" on disk but shown as the app's name.
        rcCopyText(selected.map { rcIsCloudAppFolder($0.path, home: home) ? FileManager.default.displayName(atPath: $0.path) : $0.lastPathComponent }
            .joined(separator: "\n"))
        PathBar.shared.done("Name copied")
    }
}
