import AppKit
import ApplicationServices
import CoreGraphics

// Finder, Windows style: Return opens the selection, Delete/Backspace goes back.
// Only when Finder is frontmost, no modifier is held, and keyboard focus is on
// a file view (never while renaming, in the search box, or in a dialog).
// The same in other apps' open and save windows (see FilePicker).
public let KEY_RETURN: Int64 = 36
let KEY_DELETE: Int64 = 51  // the Mac "delete" key = Backspace
public let KEY_DOWN_ARROW: Int64 = 125, KEY_UP_ARROW: Int64 = 126, KEY_LEFT_ARROW: Int64 = 123, KEY_RIGHT_ARROW: Int64 = 124, KEY_PAGE_UP: Int64 = 116, KEY_PAGE_DOWN: Int64 = 121, KEY_TAB: Int64 = 48, KEY_ENTER: Int64 = 76
let KEY_LEFT_BRACKET: Int64 = 33
let KEY_X: Int64 = 7, KEY_C: Int64 = 8, KEY_V: Int64 = 9  // ANSI positions
public let KEY_G: Int64 = 5
/// "." where it needs Shift (French, Belgian).
public let KEY_SHIFTED_PERIOD: Int64 = 43
// AXDesktop: the Desktop, an AXGroup told apart by its subrole.
let FINDER_FILE_VIEW_ROLES: Set<String> = ["AXList", "AXOutline", "AXBrowser", "AXTable", "AXDesktop"]
// Every key press and click passes through our event tap before any app sees
// it, so the tap callback must never wait on anything. Whether Finder is
// frontmost with a file view focused is polled on a background thread this
// often; the callback only reads the result.
let FINDER_POLL_SECONDS = 0.1
// Launcher panels that take the keyboard while Finder stays frontmost (and its
// file view stays "focused" inside Finder). macOS won't say which app has
// keyboard focus, so the keys are left alone whenever one of these apps has a
// panel on screen. Names are window owner names; on macOS 26, Cmd+Space opens
// a panel owned by "Siri".
let LAUNCHER_PANEL_OWNERS: Set<String> = ["Spotlight", "Siri", "Raycast", "Alfred"]
let LAUNCHER_PANEL_MIN_HEIGHT = 40.0  // skips their menu bar icons
// Open and save windows (file pickers) in any app carry these accessibility
// identifiers on their window or sheet (Apple's UI tests find them by these names).
enum FilePicker: String { case open = "open-panel", save = "save-panel" }
// If macOS reports the tap as too slow this many times within the window, we
// stop intercepting keys (and then clicks) instead of re-arming it, so it can
// never make the keyboard or trackpad laggy.
let TAP_TIMEOUT_LIMIT = 2
let TAP_TIMEOUT_WINDOW = 120.0
let PRESS_GUARD_RETRY_SECONDS = 600.0

/// What ⌘X / ⌘V become in Finder.
public struct CutRemap: Equatable {
    public enum Action { case cut, copy, paste, cancel }
    public let key: Int64
    public let flags: CGEventFlags
    public let action: Action
}

/// Runs `look` every `seconds` on the main thread, until its timer is invalidated.
/// Also while an alert, app chooser or menu of ours is open: `scheduledTimer` stops then.
public func every(_ seconds: Double, _ look: @escaping (Timer) -> Void) -> Timer {
    let t = Timer(timeInterval: seconds, repeats: true, block: look)
    RunLoop.main.add(t, forMode: .common)
    return t
}

/// After ⌘X became ⌘C: what to do with the clipboard.
public enum CutClipboard: Equatable { case take, wait, giveUp }

/// Finder's files count as cut only once the clipboard changed after ⌘X. With
/// nothing selected Finder copies nothing, and an older copy must not become a
/// cut (⌘V would move it). Finder gets `limit` seconds to copy.
public func cutClipboardStep(countAtCut: Int, count: Int, waited: Double, limit: Double = 1) -> CutClipboard {
    if count != countAtCut { return .take }
    return waited >= limit ? .giveUp : .wait
}

/// A cut is over once something else is on the clipboard (⌘V would move the wrong thing)
/// or none of its files are where they were.
public func cutEnded(countAtCut: Int, count: Int, items: [URL], exists: (URL) -> Bool) -> Bool {
    count != countAtCut || !items.contains(where: exists)
}

/// Paste Here failed for some files: the ones to cut again. Those still there, and
/// none if something else was cut or copied meanwhile.
public func cutAgain(failed: [URL], cutNow: [URL], countAtPaste: Int, count: Int, exists: (URL) -> Bool) -> [URL] {
    cutNow.isEmpty && count == countAtPaste ? failed.filter(exists) : []
}

/// Set by the app: something is cut, so ⌘V in Finder moves instead of copying.
public var cutPending = false
/// Set by the app: its path box has the keyboard, though Finder is still in front.
public var pathBarOpen = false
/// Keycode of C in the current keyboard layout (the app keeps it current).
public var copyKeycode: Int64 = KEY_C
/// Keycode of [ in the current layout: Finder's Back is ⌘[. nil when [ needs
/// another key held (German): Delete is then left alone.
public var backKeycode: Int64? = KEY_LEFT_BRACKET

/// The key that gives `c` with ⌘ held on a keyboard layout ('uchr' data). Urdu, Russian
/// and others type their own letters without ⌘, and US ones with it.
public func keycode(of c: Character, layout: Data, keyboardType: UInt32) -> Int64? {
    layout.withUnsafeBytes { buf in
        guard let keys = buf.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
        return (0..<UInt16(64)).first { code in  // the keypad, which has its own ".", comes after
            var dead: UInt32 = 0, length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            UCKeyTranslate(keys, code, UInt16(kUCKeyActionDown), 1, keyboardType,  // 1: ⌘ held
                           OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &chars)
            return String(utf16CodeUnits: chars, count: length) == String(c)
        }.map(Int64.init)
    }
}
/// Called on the main thread after ⌘X became Copy, and after ⌘V became a move.
public var finderCutHandler: ((CutRemap.Action) -> Void)?
/// Called on the main thread after ⌘G in a Finder file view or in an open or save window.
public var pathKeyHandler: (() -> Void)?

/// Windows-style keys in Finder: Return opens the selection (Cmd+Down),
/// Delete/Backspace goes back (Cmd+[). Decided on key-down and remembered
/// until the matching key-up, so an app never sees a mismatched up.
final class FinderKeys {
    var active: [Int64: Int64] = [:]  // original keycode -> remapped keycode, while held
    var cutActive: [Int64: (Int64, CGEventFlags)] = [:]  // ⌘X / ⌘V remaps, while held
    var remapNow = false  // written by the poll thread, read by the tap
    /// Set while a file picker's file list has focus in the front app; same threads. Never text:
    /// the poll thread could free it while the tap reads it, which crashes the app.
    var pickerNow: FilePicker?
    var inPicker = false  // the same, or its name or search field: ⌘G works there too
    private var pickerApp: (pid: pid_t, el: AXUIElement)?
    private var lastFocused: AXUIElement?, lastPanel: FilePicker?, lastIsList = false
    var busy = false  // the app in front was too slow to answer
    private var stopped = false
    private var app: AXUIElement?
    private var nextLookup = 0.0

    func start() {
        let t = Thread { [self] in
            while !stopped {
                let finderView = shouldRemap()
                remapNow = finderView
                let picker = finderView ? nil : pickerPanel()
                inPicker = picker != nil
                pickerNow = lastIsList ? picker : nil
                Thread.sleep(forTimeInterval: FINDER_POLL_SECONDS)
            }
        }
        t.qualityOfService = .utility
        t.start()
    }

    func stop() {
        stopped = true
        remapNow = false
        pickerNow = nil
        inPicker = false
    }

    private func finder() -> AXUIElement? {
        if let app { return app }
        let now = env.monotonic()
        if now < nextLookup { return nil }
        nextLookup = now + 5
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")
            .first?.processIdentifier else { return nil }
        let a = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(a, 0.1)
        app = a
        return a
    }

    private func attr(_ el: AXUIElement, _ name: String) -> (AXError, CFTypeRef?) {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(el, name as CFString, &value)
        if err == .cannotComplete { busy = true }
        return (err, value)
    }

    func shouldRemap() -> Bool {
        // Free local check first, so Finder gets no AX messages while another app is in front.
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
              let app = finder() else { return false }
        return FinderKeys.decide(
            frontmost: {
                let (err, front) = attr(app, "AXFrontmost")
                if err != .success { self.app = nil }  // Finder restarted or is not answering
                return (front as? Bool) ?? false
            },
            launcherOpen: FinderKeys.launcherOpen,
            focusedRole: {
                let (err, focused) = attr(app, "AXFocusedUIElement")
                guard err == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
                let f = focused as! AXUIElement
                let role = attr(f, "AXRole").1 as? String
                if role == "AXGroup", attr(f, "AXSubrole").1 as? String == "AXDesktop" { return "AXDesktop" }
                return role
            })
    }

    /// In another app's open or save window, with its file list or a text field focused: which kind, else nil.
    /// Runs on the poll thread.
    private func pickerPanel() -> FilePicker? {
        guard features.finderKeys || features.pathKey, let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != "com.apple.finder", front.processIdentifier != getpid() else { return nil }
        let pid = front.processIdentifier
        if pickerApp?.pid != pid {
            let a = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(a, 0.1)
            pickerApp = (pid, a)
            lastFocused = nil
        }
        let (err, value) = attr(pickerApp!.el, "AXFocusedUIElement")
        guard err == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return pickerPanel(focused: value as! AXUIElement, find: findPicker, launcherOpen: FinderKeys.launcherOpen)
    }

    /// The same focused list is answered from memory, but a launcher can open over it at any time.
    func pickerPanel(focused: AXUIElement, find: (AXUIElement) -> FilePicker?, launcherOpen: () -> Bool) -> FilePicker? {
        if lastFocused.map({ CFEqual($0, focused) }) != true {
            busy = false
            lastPanel = find(focused)
            lastFocused = busy ? nil : focused  // no answer yet: ask again next time
        }
        return lastPanel.flatMap { launcherOpen() ? nil : $0 }
    }

    private func findPicker(_ focused: AXUIElement) -> FilePicker? {
        lastIsList = false
        guard let app = pickerApp?.el else { return nil }
        return pickerWindow(focused, in: app) { [self] el, name in
            let value = attr(el, name).1
            if name == kAXRoleAttribute, CFEqual(el, focused) { lastIsList = value as? String != kAXTextFieldRole }
            return value
        }?.kind
    }

    /// What Return or Delete becomes in a file picker. Return opens the selected folder
    /// only in open windows: in a save window it must keep saving.
    static func pickerKey(_ keycode: Int64, panel: FilePicker?, back: Int64?) -> Int64? {
        guard let panel else { return nil }
        if keycode == KEY_DELETE { return back }
        return keycode == KEY_RETURN && panel == .open ? KEY_DOWN_ARROW : nil
    }

    /// The remap decision, evaluated lazily in order (cheapest first).
    static func decide(frontmost: () -> Bool, launcherOpen: () -> Bool, focusedRole: () -> String?) -> Bool {
        guard frontmost() else { return false }
        if launcherOpen() { return false }  // Spotlight or another panel has the keyboard
        guard let role = focusedRole() else { return false }
        return FINDER_FILE_VIEW_ROLES.contains(role)
    }

    /// True while Spotlight, Raycast, Alfred or a similar panel is on screen
    /// above normal windows.
    static func launcherOpen() -> Bool {
        if pathBarOpen { return true }
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return false }
        for info in list {
            guard let owner = info[kCGWindowOwnerName as String] as? String,
                  LAUNCHER_PANEL_OWNERS.contains(owner) else { continue }
            if (info[kCGWindowLayer as String] as? Int ?? 0) == 0 { continue }  // an ordinary app window
            if let b = info[kCGWindowBounds as String], let rect = CGRect(dictionaryRepresentation: b as! CFDictionary),
               rect.height < LAUNCHER_PANEL_MIN_HEIGHT { continue }
            return true
        }
        return false
    }

    /// ⌘X in a Finder file view becomes ⌘C and starts a cut; ⌘V while something
    /// is cut becomes ⌥⌘V, Finder's own Move Item Here (its progress, Undo and
    /// name-clash questions). Typing a name or searching keeps the normal keys.
    /// The letter is read from the event, so it follows the keyboard layout.
    static func cutPaste(letter: String, keycode: Int64, flags: CGEventFlags, fileView: Bool,
                         cutPending: Bool, copyKey: Int64) -> CutRemap? {
        guard fileView, flags.intersection(MODIFIER_MASK) == .maskCommand else { return nil }
        let l = letter.isEmpty ? (keycode == KEY_X ? "x" : keycode == KEY_V ? "v" : keycode == KEY_C ? "c" : "") : letter.lowercased()
        if l == "x" { return CutRemap(key: copyKey, flags: .maskCommand, action: .cut) }
        if l == "v", cutPending { return CutRemap(key: keycode, flags: [.maskCommand, .maskAlternate], action: .paste) }
        // ⌘C passes as is and pauses the cut, so a quick ⌘V copies (see CutBoard .copy).
        if l == "c", cutPending { return CutRemap(key: keycode, flags: .maskCommand, action: .copy) }
        return nil
    }

    /// Esc in a Finder file view while something is cut cancels the cut. Esc still
    /// reaches Finder; while renaming it ends the rename instead.
    static func cancelsCut(keycode: Int64, flags: CGEventFlags, fileView: Bool, cutPending: Bool) -> Bool {
        keycode == 53 && fileView && cutPending && flags.intersection(MODIFIER_MASK).isEmpty
    }

    private func handleCut(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let keycode = event.getIntegerValueField(.keyboardEventKeycode)
        if let (key, flags) = cutActive[keycode] {  // key-up of a remapped key
            if type == .keyUp { cutActive[keycode] = nil }
            event.setIntegerValueField(.keyboardEventKeycode, value: key)
            event.flags = flags
            return true
        }
        guard type == .keyDown, features.finderCut else { return false }
        if FinderKeys.cancelsCut(keycode: keycode, flags: event.flags, fileView: remapNow, cutPending: cutPending) {
            DispatchQueue.main.async { finderCutHandler?(.cancel) }
            return false
        }
        guard let r = FinderKeys.cutPaste(letter: letter(of: event), keycode: keycode,
                                          flags: event.flags, fileView: remapNow, cutPending: cutPending,
                                          copyKey: copyKeycode) else { return false }
        cutActive[keycode] = (r.key, r.flags)
        event.setIntegerValueField(.keyboardEventKeycode, value: r.key)
        event.flags = r.flags
        if r.action == .copy { cutPending = false }  // before ⌘V can arrive
        DispatchQueue.main.async { finderCutHandler?(r.action) }
        return true
    }

    /// What the key types on the user's keyboard layout.
    private func letter(of event: CGEvent) -> String {
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
        return String(utf16CodeUnits: chars, count: length)
    }

    /// ⌘G in a Finder file view opens the path box; Finder has no use for it (Go to Folder is ⇧⌘G). Not while typing a name.
    /// The same in open and save windows.
    func opensPathBox(_ type: CGEventType, _ event: CGEvent) -> Bool {
        guard type == .keyDown, features.pathKey, remapNow || inPicker, event.flags.intersection(MODIFIER_MASK) == .maskCommand else { return false }
        let l = letter(of: event)
        guard l.isEmpty ? event.getIntegerValueField(.keyboardEventKeycode) == KEY_G : l.lowercased() == "g" else { return false }
        if !isRepeat(event) { DispatchQueue.main.async { pathKeyHandler?() } }
        return true
    }

    private func isRepeat(_ event: CGEvent) -> Bool { event.getIntegerValueField(.keyboardEventAutorepeat) != 0 }

    /// Held ⌘X or ⌘V: once is enough. Copying again would change the clipboard, which ends the cut.
    func dropsRepeat(_ type: CGEventType, _ event: CGEvent) -> Bool {
        type == .keyDown && isRepeat(event) && cutActive[event.getIntegerValueField(.keyboardEventKeycode)] != nil
    }

    /// Remaps the event in place when appropriate. Runs inside the event tap:
    /// no I/O, no IPC, nothing that can wait.
    func handle(_ type: CGEventType, _ event: CGEvent) -> CGEvent {
        let keycode = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .keyDown && !isRepeat(event) {
            // A new press: the last key-up may never have come (a password box took the keyboard).
            active[keycode] = nil
            cutActive[keycode] = nil
        }
        if handleCut(type, event) { return event }
        let target: Int64
        if type == .keyUp {
            guard let t = active.removeValue(forKey: keycode) else { return event }
            target = t
        } else if let t = active[keycode] {
            target = t  // key repeat keeps the decision
        } else {
            let finderKey = keycode == KEY_RETURN ? KEY_DOWN_ARROW : keycode == KEY_DELETE ? backKeycode : nil
            guard features.finderKeys, event.flags.intersection(MODIFIER_MASK).isEmpty,  // Cmd+Delete etc. untouched
                  let t = remapNow ? finderKey : FinderKeys.pickerKey(keycode, panel: pickerNow, back: backKeycode)
            else { return event }
            target = t
            active[keycode] = t
        }
        event.setIntegerValueField(.keyboardEventKeycode, value: target)
        event.flags.insert(.maskCommand)
        return event
    }
}

let pressGuardCallback: CGEventTapCallBack = { _, type, event, refcon in
    let guard_ = Unmanaged<PressGuard>.fromOpaque(refcon!).takeUnretainedValue()
    return guard_.handle(type, event).map { Unmanaged.passUnretained($0) }
}

/// While a tap-drag holds the button, macOS still reports the finger as moves with no button down.
/// Safari ends the drag at the first of those: only a letter or two got selected. So they become
/// drag moves, as with a real press. Not when a held tap became the drag (Desktop, Mission Control):
/// those work without it.
let dragMoveCallback: CGEventTapCallBack = { _, type, event, _ in
    Unmanaged.passUnretained(dragMove(type, event))
}

func dragMove(_ type: CGEventType, _ event: CGEvent) -> CGEvent {
    guard type == .mouseMoved, anyDragActive() else { return event }
    event.type = .leftMouseDragged
    event.setIntegerValueField(.mouseEventClickState, value: 1)
    return event
}

/// Its event tap is off except during such a drag, so ordinary moves never pass through TouchSnap.
let dragMovePort = Locked<CFMachPort?>(wrappedValue: nil)

/// Something several threads read and replace. Without the lock, one could free it while another takes it, which crashes the app.
@propertyWrapper final class Locked<T> {
    private let lock = NSLock()
    private var value: T
    init(wrappedValue: T) { value = wrappedValue }
    var wrappedValue: T {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

/// Event tap that swallows a real trackpad press (and its release) while a
/// synthetic tap-drag is in progress. Measured on a real user: when dragging a
/// window they often press the trackpad 80-150 ms after landing, i.e. after
/// the synthetic drag has already started. Without this, macOS sees two
/// button-downs and the real release ends the drag while the finger is still
/// down. Events we post are tagged and always pass through. The same tap does
/// the Finder keys and sees our own clicks for the dropped-click check.
final class PressGuard {
    // Shared by the tap, the supervisor and, while quitting, the main thread.
    @Locked var port: CFMachPort?
    @Locked var finderKeys: FinderKeys?
    var swallowUp = false
    /// While a two-finger physical click is in progress, tag its real button
    /// events with Control so macOS treats them as an instant right-click
    /// without changing selection or desyncing the button state.
    var controlClickUntil = 0.0
    var timeouts: [Double] = []
    var turnedOff = false  // macOS turned the tap off: maybe the permission is gone (see TrustWatch)
    var failed = false  // set by the tap thread, handled by the supervisor
    var retryAt = 0.0
    var createFailures = 0
    var everWorked = false
    /// Finder keys turned themselves off because macOS found the tap too slow.
    var keysPaused = false

    @discardableResult
    func start() -> Bool {
        var mask = CGEventMask(1 << CGEventType.leftMouseDown.rawValue | 1 << CGEventType.leftMouseUp.rawValue
                               | 1 << CGEventType.rightMouseDown.rawValue | 1 << CGEventType.rightMouseUp.rawValue)
        if features.finderKeys || features.finderCut || features.pathKey {
            mask |= CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        }
        guard let port = env.tapCreate(mask, Unmanaged.passUnretained(self).toOpaque()) else {
            createFailures += 1
            if createFailures == 1 { log.warning("press guard unavailable (event tap could not be created)") }
            return false
        }
        self.port = port
        createFailures = 0
        everWorked = true
        failed = false
        timeouts = []
        let moves = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                      eventsOfInterest: 1 << CGEventType.mouseMoved.rawValue, callback: dragMoveCallback, userInfo: nil)
        if let moves { CGEvent.tapEnable(tap: moves, enable: false) }
        dragMovePort.wrappedValue = moves
        let t = Thread {
            for p in [port, moves].compactMap({ $0 }) {
                CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, p, 0), .commonModes)
            }
            CGEvent.tapEnable(tap: port, enable: true)
            CFRunLoopRun()  // returns once the port is invalidated (no sources left)
        }
        t.qualityOfService = .userInteractive
        t.start()
        if features.finderKeys || features.finderCut || features.pathKey {
            keysPaused = false
            finderKeys = FinderKeys()
            finderKeys?.start()
        }
        log.info("press guard active\(features.finderKeys ? " (+ Finder keys)" : "", privacy: .public)")
        return true
    }

    /// Tears the tap down (pause, quit, feature change).
    func stop() {
        if let port { CFMachPortInvalidate(port) }
        port = nil
        if let moves = dragMovePort.wrappedValue { CFMachPortInvalidate(moves) }
        dragMovePort.wrappedValue = nil
        finderKeys?.stop()
        finderKeys = nil
        swallowUp = false
    }

    /// Called by the supervisor after repeated tap timeouts: tear the tap down
    /// and come back with less (keys off first, then clicks paused).
    func recover() {
        if finderKeys != nil {
            stop()
            features.finderKeys = false
            features.finderCut = false
            features.pathKey = false
            keysPaused = true
            log.warning("macOS reported the event tap as too slow; Finder keys are off until TouchSnap restarts so typing can't lag")
        } else {
            stop()
            retryAt = env.monotonic() + PRESS_GUARD_RETRY_SECONDS
            log.warning("macOS reported the event tap as too slow; press guard paused for 10 minutes")
        }
        failed = false
    }

    /// The tap callback. Returns nil to drop the event.
    func handle(_ type: CGEventType, _ event: CGEvent) -> CGEvent? {
        switch type {
        case .tapDisabledByTimeout:
            // macOS turned the tap off because we answered too slowly.
            turnedOff = true
            let now = env.monotonic()
            timeouts = timeouts.filter { now - $0 < TAP_TIMEOUT_WINDOW } + [now]
            if timeouts.count >= TAP_TIMEOUT_LIMIT {
                failed = true  // leave it off; the supervisor scales back
            } else {
                env.tapEnable(port, true)
            }
            return event
        case .tapDisabledByUserInput:
            turnedOff = true
            env.tapEnable(port, true)
            return event
        case .keyDown, .keyUp:
            guard let finderKeys else { return event }
            return finderKeys.dropsRepeat(type, event) || finderKeys.opensPathBox(type, event) ? nil : finderKeys.handle(type, event)
        default:
            break
        }
        if event.getIntegerValueField(.eventSourceUserData) == SYNTHETIC_TAG {
            if type == .leftMouseDown { postCheck.seen = env.monotonic() }
            return event  // one of ours
        }
        // Native right-button events from a two-finger gesture would compete
        // with our synthetic Control+click (and on 27.3.1 can trap the pointer).
        if features.rightClick && activeTouchFingers >= 2,
           type == .rightMouseDown || type == .rightMouseUp {
            log.debug("native two-finger right button swallowed")
            return nil
        }
        // A two-finger physical press emits a hardware left click. Retag it as
        // Control+click (real down/up, so subsequent one-finger clicks stay intact).
        if features.rightClick && type == .leftMouseDown,
           activeTouchFingers >= 2 || env.monotonic() < controlClickUntil {
            controlClickUntil = env.monotonic() + 0.5
            event.flags.insert(.maskControl)
            log.debug("two-finger physical press retagged as Control+click")
            return event
        }
        if type == .leftMouseUp && env.monotonic() < controlClickUntil {
            event.flags.insert(.maskControl)
            controlClickUntil = 0
            return event
        }
        if type == .leftMouseDown {
            if anyDragActive() {
                swallowUp = true
                log.debug("physical press during tap-drag swallowed")
                return nil
            }
            swallowUp = false  // a real down means any earlier press has ended
        } else if type == .leftMouseUp && swallowUp {
            swallowUp = false
            log.debug("physical release swallowed")
            return nil
        }
        return event
    }
}
