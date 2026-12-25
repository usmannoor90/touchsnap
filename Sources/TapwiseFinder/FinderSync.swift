import Cocoa
import FinderSync
import TapwiseCore

/// Tapwise's items in Finder's right-click menu. Runs sandboxed inside Finder:
/// it builds the menu and copies text itself, and hands anything that changes
/// files to the Tapwise app as a distributed notification.
@objc(TapwiseFinderSync)
final class TapwiseFinderSync: FIFinderSync, RCMenuHandler {
    private var settings = RCSettings.default
    private var pending: [RCRequest] = []   // requests waiting for Tapwise to start
    private var giveUp: DispatchWorkItem?
    /// Items Tapwise holds from Cut; Paste Here shows only while there are some.
    private var cutCount = 0
    /// Whether Finder shows hidden files, as Tapwise last reported.
    private var showingHidden = false
    /// Paths showing the scissors badge.
    private var badged: Set<String> = []
    private let openCheck = RCOpenCheck()

    override init() {
        super.init()
        loadSettings()
        watchVolumes()
        let ws = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            ws.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.watchVolumes() }
        }
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init(RCNames.settingsChanged), object: nil, queue: .main) { [weak self] _ in
            self?.loadSettings()
            self?.openCheck.clear()  // a newly added app may have been installed since
        }
        dnc.addObserver(forName: .init(RCNames.ready), object: nil, queue: .main) { [weak self] _ in self?.flush() }
        dnc.addObserver(forName: .init(RCNames.cutChanged), object: nil, queue: .main) { [weak self] n in
            // The broadcast reaches every app, so it has the count only; the paths are in a file only we can read.
            self?.cutCount = rcCutDecode(n.object as? String).count
            self?.badge(rcCutDecode(Self.privateFile(RCNames.cutPath)).paths)
        }
        FIFinderSyncController.default().setBadgeImage(Self.scissors, label: "Cut", forBadgeIdentifier: "cut")
        dnc.addObserver(forName: .init(RCNames.hiddenChanged), object: nil, queue: .main) { [weak self] n in
            self?.showingHidden = (n.object as? String) == "1"
        }
        // Started after a cut (Finder restarted, a new upload window): it was announced before this copy listened.
        let cut = rcCutDecode(Self.privateFile(RCNames.cutPath))
        cutCount = cut.count
        badge(cut.paths)
    }

    // MARK: Cut badges

    /// Cut files get a scissors badge until they are pasted or the cut ends.
    /// After an update the old copy keeps running beside the new one: a copy whose
    /// program file was replaced stays quiet. (A lock held for good can't do this:
    /// each file picker runs its own copy, and that copy would take it from Finder's.)
    private static let ownInode = programInode()
    private static func programInode() -> UInt64 {
        var st = stat()
        return stat(Bundle.main.executablePath ?? "", &st) == 0 ? UInt64(st.st_ino) : 0
    }
    static func isCurrentCopy() -> Bool { programInode() == ownInode }

    /// Whether this copy answers this right-click (see rcClaimMenu).
    static func claimMenu() -> Bool {
        let fd = open(NSTemporaryDirectory() + "menu.claim", O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { return true }  // can't tell: better a doubled menu than none
        defer { close(fd) }  // also lets go of the lock
        flock(fd, LOCK_EX)
        var buf = [UInt8](repeating: 0, count: 64)
        let n = pread(fd, &buf, buf.count, 0)
        let last = n > 0 ? String(decoding: buf[0..<n], as: UTF8.self) : nil
        let now = Date().timeIntervalSince1970, pid = getpid()
        guard rcClaimMenu(last: last, now: now, pid: pid) else { return false }
        let mine = Array("\(now) \(pid)".utf8)
        ftruncate(fd, 0)
        _ = pwrite(fd, mine, mine.count, 0)
        return true
    }

    private func badge(_ paths: [String]) {
        let now = Set(paths)
        let c = FIFinderSyncController.default()
        for p in badged.subtracting(now) { c.setBadgeIdentifier("", for: URL(fileURLWithPath: p)) }
        for p in now.subtracting(badged) { c.setBadgeIdentifier("cut", for: URL(fileURLWithPath: p)) }
        badged = now
    }

    /// White scissors on an orange disc, drawn at badge size.
    private static let scissors = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { r in
        NSColor.systemOrange.setFill()
        NSBezierPath(ovalIn: r.insetBy(dx: 2, dy: 2)).fill()
        let config = NSImage.SymbolConfiguration(pointSize: 34, weight: .bold)
            .applying(.init(paletteColors: [.white]))
        if let s = NSImage(systemSymbolName: "scissors", accessibilityDescription: "Cut")?.withSymbolConfiguration(config) {
            let size = s.size
            s.draw(in: NSRect(x: r.midX - size.width / 2, y: r.midY - size.height / 2, width: size.width, height: size.height))
        }
        return true
    }

    // MARK: Settings and drives

    private func loadSettings() {
        // The real home folder: NSHomeDirectory() points into the sandbox container.
        let home = String(cString: getpwuid(getuid())!.pointee.pw_dir)
        let url = URL(fileURLWithPath: home).appendingPathComponent(RCNames.settingsPath)
        settings = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(RCSettings.self, from: $0) } ?? .default
    }

    /// "/" alone covers only the startup disk; every mounted drive is listed too.
    private func watchVolumes() {
        let vols = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        FIFinderSyncController.default().directoryURLs = Set([URL(fileURLWithPath: "/")] + vols)
    }

    // MARK: Menu (built from memory only: Finder waits for it)

    // The button in Finder's toolbar. Finder adds it by itself; View > Customize Toolbar takes it out or back in.
    override var toolbarItemName: String { "Go to Path" }
    override var toolbarItemToolTip: String { "Type or paste a path to open it" }
    override var toolbarItemImage: NSImage {
        NSImage(systemSymbolName: "character.cursor.ibeam", accessibilityDescription: "Go to Path") ?? NSImage()
    }

    override func menu(for kind: FIMenuKind) -> NSMenu? {
        // Finder sometimes runs two copies of this extension and merges their menus:
        // the first copy to claim this right-click answers. File pickers run their own.
        guard Self.isCurrentCopy(), Self.claimMenu() else { return nil }
        if kind == .toolbarItemMenu {
            goToPath(nil)
            return nil
        }
        guard kind == .contextualMenuForItems || kind == .contextualMenuForContainer else { return nil }
        let selected = kind == .contextualMenuForItems ? (FIFinderSyncController.default().selectedItemURLs() ?? []) : []
        let menu = rcBuildMenu(settings, selected: selected, cutCount: cutCount, showingHidden: showingHidden, openCheck: openCheck)
        // An open or save window has no toolbar button for it. The app can't move its own (Choose App).
        if let menu, !["com.apple.finder", RCNames.appID].contains(NSWorkspace.shared.frontmostApplication?.bundleIdentifier) {
            let i = NSMenuItem(title: "Go to Path\u{2026}", action: #selector(goToPath(_:)), keyEquivalent: "")
            i.image = settings.icons.icon("character.cursor.ibeam", for: .copyPath)
            menu.addItem(i)
        }
        return menu
    }

    /// A menu can't hold a text field, so the app opens its own box. Recents and iCloud Drive give no folder.
    @objc func goToPath(_ sender: AnyObject?) {
        queue(RCRequest(action: .openIn, target: FIFinderSyncController.default().targetedURL()?.path ?? "", items: [], option: RCNames.goToPath))
    }

    /// Where new items go: the right-clicked folder, else the window's folder.
    private func createTarget() -> URL? {
        let c = FIFinderSyncController.default()
        return rcCreateTarget(selected: c.selectedItemURLs() ?? [], folder: c.targetedURL())
    }

    // MARK: Actions done here

    @objc func copyPath(_ sender: AnyObject?) {
        let c = FIFinderSyncController.default()
        let urls = c.selectedItemURLs() ?? []
        rcCopyPaths(urls.isEmpty ? [c.targetedURL()].compactMap { $0 } : urls, windows: NSEvent.modifierFlags.contains(.option))
    }

    @objc func copyName(_ sender: AnyObject?) {
        rcCopyText((FIFinderSyncController.default().selectedItemURLs() ?? []).map(\.lastPathComponent).joined(separator: "\n"))
    }

    // MARK: Actions done by Tapwise

    @objc func newFile(_ sender: AnyObject?) {
        guard let item = sender as? NSMenuItem, let option = rcNewFileOption(tag: item.tag, settings) else { return }
        send(.newFile, option: option)
    }

    @objc func newFolder(_ sender: AnyObject?) { send(.newFolder, option: nil) }

    @objc func paste(_ sender: AnyObject?) { send(.paste, option: nil) }

    @objc func hiddenFiles(_ sender: AnyObject?) {
        showingHidden.toggle()  // Tapwise confirms with hiddenChanged
        send(.hiddenFiles, option: nil)
    }

    @objc func cut(_ sender: AnyObject?) {
        let c = FIFinderSyncController.default()
        let items = (c.selectedItemURLs() ?? []).map(\.path)
        guard !items.isEmpty, let dir = c.targetedURL() else { NSSound.beep(); return }
        guard queue(RCRequest(action: .cut, target: dir.path, items: items, option: nil)) else { return }
        cutCount = items.count  // Tapwise confirms with cutChanged
    }

    @objc func chooseApp(_ sender: AnyObject?) {
        let c = FIFinderSyncController.default()
        let items = (c.selectedItemURLs() ?? []).map(\.path)
        guard let dir = c.targetedURL() else { NSSound.beep(); return }
        queue(RCRequest(action: .openIn, target: dir.path, items: items, option: RCNames.chooseApp))
    }

    @objc func openIn(_ sender: AnyObject?) {
        guard let item = sender as? NSMenuItem, settings.apps.indices.contains(item.tag) else { return }
        let c = FIFinderSyncController.default()
        let items = (c.selectedItemURLs() ?? []).map(\.path)
        guard let dir = c.targetedURL() else { NSSound.beep(); return }
        queue(RCRequest(action: .openIn, target: dir.path, items: items, option: settings.apps[item.tag].id))
    }

    private func send(_ action: RCAction, option: String?) {
        guard let dir = createTarget() else { NSSound.beep(); return }
        queue(RCRequest(action: action, target: dir.path, items: [], option: option))
    }

    /// false (and a beep) when the request is too big to send.
    @discardableResult
    private func queue(_ r: RCRequest) -> Bool {
        guard r.encoded() != nil else { NSSound.beep(); return false }
        pending.append(r)
        if giveUp != nil { return true }  // the app is starting: they all go once it is ready
        if NSRunningApplication.runningApplications(withBundleIdentifier: RCNames.appID).isEmpty {
            launchTapwise()
        } else {
            flush()
        }
        return true
    }

    /// A file in the app's settings folder, from the real home (ours is the sandbox's).
    private static func privateFile(_ path: String) -> String? {
        let home = String(cString: getpwuid(getuid())!.pointee.pw_dir)
        return try? String(contentsOf: URL(fileURLWithPath: home).appendingPathComponent(path), encoding: .utf8)
    }

    private func flush() {
        giveUp?.cancel()
        giveUp = nil
        let dnc = DistributedNotificationCenter.default()
        // Read at each send: the app may have made it after this extension started.
        let secret = Self.privateFile(RCNames.tokenPath)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        for r in pending {
            guard let s = rcSign(r, secret: secret).encoded() else { continue }
            dnc.postNotificationName(.init(RCNames.request), object: s, userInfo: nil, deliverImmediately: true)
        }
        pending.removeAll()
    }

    /// Tapwise posts "ready" once it listens; until then requests wait (5 s at most).
    private func launchTapwise() {
        // .../Tapwise.app/Contents/PlugIns/TapwiseFinder.appex
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = false
        NSWorkspace.shared.openApplication(at: app, configuration: cfg)
        let w = DispatchWorkItem { [weak self] in
            self?.giveUp = nil
            self?.pending.removeAll()
            NSSound.beep()
        }
        giveUp = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: w)
    }
}
