import AppKit
import TapwiseCore
import os

private let rcLog = Logger(subsystem: "io.github.usmannoor90.Tapwise", category: "finder")

/// Does the file work for Tapwise's Finder right-click menu. The sandboxed
/// extension can't change files, so it posts each click here.
final class RightClickActions {
    static let shared = RightClickActions()
    private let queue = DispatchQueue(label: "Tapwise.rightClick")
    private let creating = DispatchQueue(label: "Tapwise.create")  // its own, so New Folder never waits for a long move
    /// Whether Finder shows hidden files. Read from Finder's setting when it has one.
    private(set) var showingHidden = RightClickActions.finderShowsHidden() ?? false

    /// Requests must be signed with the secret only the extension can read (see RCVerifier).
    private var verifier = RCVerifier(secret: nil)

    func start() {
        verifier = RCVerifier(secret: Self.loadOrCreateSecret())
        // Never stop the extension after an update: macOS has already swapped in the new one,
        // and Finder doesn't start a killed one again (the menu was gone until Finder restarted).
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init(RCNames.request), object: nil, queue: .main) { [weak self] n in
            // Any local program can post this: decode strictly, act only on known actions.
            guard let self, let s = n.object as? String, let req = RCRequest.decode(s) else { return }
            guard self.verifier.accept(req) else { rcLog.debug("request \(req.action.rawValue, privacy: .public): refused"); return }
            rcLog.debug("request \(req.action.rawValue, privacy: .public): ok")
            self.handle(req)
        }
        // The extension holds clicks made while Tapwise was starting until it hears this.
        dnc.postNotificationName(.init(RCNames.ready), object: nil, userInfo: nil, deliverImmediately: true)
        postHidden()
    }

    /// The secret on file, or a new random one, readable only by this user (and so
    /// by the extension, which reads it again for each request).
    private static func loadOrCreateSecret() -> String? {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(RCNames.tokenPath)
        if let s = try? String(contentsOf: url, encoding: .utf8), s.count >= 64 { return s }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        let secret = bytes.map { String(format: "%02x", $0) }.joined()
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(secret.utf8).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            return nil  // no secret on file: every request is refused rather than trusted
        }
        return secret
    }

    func handle(_ req: RCRequest) {
        if req.action == .openIn, req.option == RCNames.goToPath { return PathBar.shared.show(folder: req.target) }  // changes no files: fine in any folder
        // Clicks come from Finder or from another app's file picker (an upload or
        // save window), signed by the extension, or from our own menu (CloudMenu).
        // Never in system or Library folders.
        let home = String(cString: getpwuid(getuid())!.pointee.pw_dir)
        guard rcRequestAllowed(req, home: home) else {
            // Say so: a silent refusal looks like a broken menu.
            Self.alert("TouchSnap can\u{2019}t do that here", "TouchSnap leaves system folders, like Library, and apps\u{2019} own iCloud folders alone.")
            // The extension already counted on these: tell it what is really so.
            if req.action == .cut { CutBoard.shared.post() }
            if req.action == .hiddenFiles { postHidden() }
            return
        }
        let inFinder = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        switch req.action {
        case .newFile, .newFolder:
            creating.async {
                let result = Result { try rcCreate(req) }
                DispatchQueue.main.async {
                    switch result {
                    // A file picker shows the new item itself: don't pull Finder forward.
                    case .success(let url): if inFinder && rcRevealInWindow(url.deletingLastPathComponent(), home: home) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    case .failure(let e): Self.alert("Couldn't create the item", e.localizedDescription)
                    }
                }
            }
        case .openIn where req.option == RCNames.chooseApp:
            chooseApp(for: rcOpenURLs(req))
        case .openIn:
            // Only apps the user added on the Right-Click Menu page, looked up by id.
            guard let plan = rcOpenPlan(req, RCStore.load(), isTerminal: Self.isTerminal) else { return }
            guard plan.app.pathExtension == "app", FileManager.default.fileExists(atPath: plan.app.path) else {
                Self.alert("Couldn\u{2019}t open the app", "\u{201C}\(plan.app.path)\u{201D} is gone. Remove it on TouchSnap\u{2019}s Right-Click Menu page or add it again.")
                return
            }
            NSWorkspace.shared.open(plan.urls, withApplicationAt: plan.app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                guard let error else { return }
                DispatchQueue.main.async { Self.alert("Couldn\u{2019}t open in \(plan.app.deletingPathExtension().lastPathComponent)", error.localizedDescription) }
            }
        case .cut, .paste:
            if req.action == .cut {
                CutBoard.shared.cut(req.items.map { URL(fileURLWithPath: $0) })
            } else {
                paste(into: URL(fileURLWithPath: req.target, isDirectory: true))
            }
        case .hiddenFiles:
            toggleHiddenFiles()
        case .copyPath, .copyName:
            break  // done by the extension itself
        }
    }

    /// Show Hidden Files: presses ⌘⇧. for the window whose menu was just
    /// clicked (Finder or a file picker), so it switches at once without restarting Finder.
    private func toggleHiddenFiles() {
        let before = Self.finderShowsHidden()
        Self.press(currentKeycode(of: ".") ?? KEY_SHIFTED_PERIOD, [.maskCommand, .maskShift])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            let after = Self.finderShowsHidden()
            // Use Finder's own setting when it changed; otherwise count the toggle.
            self.showingHidden = after != nil && after != before ? after! : !self.showingHidden
            self.postHidden()
        }
    }

    static func isTerminal(_ app: URL) -> Bool { Bundle(url: app)?.bundleIdentifier.map(RCOpenCheck.terminals.contains) ?? false }

    /// Presses a shortcut in the app in front.
    static func press(_ key: Int64, _ flags: CGEventFlags) {
        let src = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(key), keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    /// Types a text in the app in front, whatever the keyboard layout. One key press holds 20 units at most.
    static func type(_ text: String) {
        let src = CGEventSource(stateID: .hidSystemState)
        var rest = Substring(text)
        while !rest.isEmpty {
            var part = rest.prefix(20)
            while part.utf16.count > 20, part.count > 1 { part = part.dropLast() }  // an emoji counts for more than one
            rest = rest[part.endIndex...]
            let units = Array(part.utf16)
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: down)
                e?.flags = []
                e?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                e?.post(tap: .cghidEventTap)
            }
        }
    }

    private func postHidden() {
        DistributedNotificationCenter.default().postNotificationName(
            .init(RCNames.hiddenChanged), object: showingHidden ? "1" : "0", userInfo: nil, deliverImmediately: true)
    }

    /// Finder's "AppleShowAllFiles" setting (a bool, or "YES"/"TRUE"/"1"), nil when unset.
    private static func finderShowsHidden() -> Bool? {
        CFPreferencesAppSynchronize("com.apple.finder" as CFString)
        let v = CFPreferencesCopyAppValue("AppleShowAllFiles" as CFString, "com.apple.finder" as CFString)
        if let b = v as? Bool { return b }
        if let s = v as? String { return ["1", "yes", "true"].contains(s.lowercased()) }
        return nil
    }

    /// "Choose App…": pick any app, open the items in it, and (ticked by default)
    /// keep it in Open in for next time.
    func chooseApp(for urls: [URL]) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Open"
        let what = urls.count == 1 ? "\u{201C}\(urls[0].lastPathComponent)\u{201D}" : "\(urls.count) items"
        panel.message = "Choose an app to open \(what)."
        let keep = NSButton(checkboxWithTitle: "Add to the \u{201C}Open in\u{201D} menu", target: nil, action: nil)
        keep.state = .on
        panel.accessoryView = keep
        panel.isAccessoryViewDisclosed = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let app = panel.url else { return }
        if keep.state == .on {
            var s = RCStore.load()
            s.rememberApp(name: (FileManager.default.displayName(atPath: app.path) as NSString).deletingPathExtension, path: app.path)
            RCStore.save(s)
        }
        NSWorkspace.shared.open(Self.isTerminal(app) ? rcFoldersOnly(urls) : urls, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            guard let error else { return }
            DispatchQueue.main.async { Self.alert("Couldn\u{2019}t open in \(app.deletingPathExtension().lastPathComponent)", error.localizedDescription) }
        }
    }

    /// Before quitting: a move cut short between drives leaves half a file under its real name.
    /// shortcut: the app doesn't respond meanwhile; show progress if long moves turn out common.
    func finishMoves() { queue.sync {} }

    /// Paste Here moves not finished yet. Main thread only.
    private var movesRunning = 0

    /// Runs `done` once no move is running. False, and never runs it, when none is.
    func whenMovesFinish(_ done: @escaping () -> Void) -> Bool {
        guard movesRunning > 0 else { return false }
        queue.async { DispatchQueue.main.async(execute: done) }
        return true
    }

    private func paste(into dir: URL) {
        let items = CutBoard.shared.takeForPaste()
        guard !items.isEmpty else { return }
        movesRunning += 1
        CutBoard.shared.movingByPasteHere(items.count)
        queue.async {
            // Across drives this copies then deletes, so it can take a while: off the main thread.
            let r = rcMove(items, into: dir)
            DispatchQueue.main.async {
                self.movesRunning -= 1
                // The user may be typing elsewhere by now: only show them if Finder is still in front.
                if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" && !(r.moved + r.copied).isEmpty && rcRevealInWindow(dir, home: String(cString: getpwuid(getuid())!.pointee.pw_dir)) { NSWorkspace.shared.activateFileViewerSelecting(r.moved + r.copied) }
                CutBoard.shared.movedByPasteHere(r.moved.count, moreRunning: self.movesRunning > 0)
                CutBoard.shared.pasteFailed(r.failed.map(\.0))
                if !r.copied.isEmpty {
                    Self.alert(r.copied.count == 1 ? "Copied 1 item, but couldn\u{2019}t remove the original" : "Copied \(r.copied.count) items, but couldn\u{2019}t remove the originals",
                               r.copied.prefix(5).map { "\u{2022} \($0.lastPathComponent)" }.joined(separator: "\n") + (r.copied.count > 5 ? "\n\u{2026}" : "")
                                   + "\n\nThe copies are complete, so keep them. What couldn\u{2019}t be removed is still in the old place: it is locked, or on a drive that can\u{2019}t be changed.")
                }
                guard !r.failed.isEmpty else { return }
                let lines = r.failed.prefix(5).map { "\u{2022} \($0.0.lastPathComponent): \($0.1.localizedDescription)" }
                Self.alert(r.failed.count == 1 ? "Couldn\u{2019}t move 1 item" : "Couldn\u{2019}t move \(r.failed.count) items",
                           lines.joined(separator: "\n") + (r.failed.count > 5 ? "\n\u{2026}" : ""))
            }
        }
    }

    static func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
}
