// Event-tap tests: Finder key remapping, the
// slow-tap cutoff, stuck-drag protection, dead-handle and dropped-click checks.
// Events are created but never posted.
import ApplicationServices
import CoreGraphics
import Foundation
import Testing
@testable import TapwiseCore

private func key(_ code: Int64, down: Bool = true, flags: CGEventFlags = []) -> CGEvent {
    let ev = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)!
    ev.flags = flags  // always: a new event starts with the keys held on the real keyboard
    return ev
}

private func code(_ ev: CGEvent) -> Int64 { ev.getIntegerValueField(.keyboardEventKeycode) }
private func hasCmd(_ ev: CGEvent) -> Bool { ev.flags.contains(.maskCommand) }

extension Engine_ {
    @Suite struct TapTests {
        init() {
            features = Features()
            env = Env()
        }

        @Test func finderKeys() {
            let fk = FinderKeys()
            fk.remapNow = false
            var ev = fk.handle(.keyDown, key(KEY_DELETE))
            #expect(code(ev) == KEY_DELETE && !hasCmd(ev), "Delete outside Finder untouched")

            fk.remapNow = true
            let start = DispatchTime.now().uptimeNanoseconds
            ev = fk.handle(.keyDown, key(KEY_RETURN))
            #expect(code(ev) == KEY_DOWN_ARROW && hasCmd(ev), "Return in Finder file view -> Cmd+Down")
            fk.remapNow = false  // focus moved mid-press: the key-up must still match
            ev = fk.handle(.keyUp, key(KEY_RETURN, down: false))
            #expect(code(ev) == KEY_DOWN_ARROW && hasCmd(ev), "matching key-up stays remapped")
            // 50 ms, not 5: shared CI Macs stall for several ms; a slow lookup in the key path takes 100+.
            #expect(DispatchTime.now().uptimeNanoseconds - start < 50_000_000, "callback is instant (<50 ms)")

            fk.remapNow = true
            ev = fk.handle(.keyDown, key(KEY_DELETE, flags: .maskCommand))
            #expect(code(ev) == KEY_DELETE, "Cmd+Delete (Move to Trash) untouched")
            backKeycode = nil
            defer { backKeycode = KEY_LEFT_BRACKET }
            ev = fk.handle(.keyDown, key(KEY_DELETE))
            #expect(code(ev) == KEY_DELETE && !hasCmd(ev), "no plain [ on this keyboard: Delete left alone")
            ev = fk.handle(.keyDown, key(0))
            #expect(code(ev) == 0 && !hasCmd(ev), "letters untouched")
        }

        // A password box can take the keyboard while a key is down, and its key-up never comes.
        // The next press, in any app, must be decided afresh.
        @Test func aLostKeyUpDoesNotChangeTheNextPress() {
            let fk = FinderKeys()
            fk.remapNow = true
            _ = fk.handle(.keyDown, key(KEY_RETURN))
            _ = fk.handle(.keyDown, key(KEY_X, flags: .maskCommand))
            fk.remapNow = false
            var ev = fk.handle(.keyDown, key(KEY_RETURN))
            #expect(code(ev) == KEY_RETURN && !hasCmd(ev), "Return in another app is Return")
            ev = fk.handle(.keyDown, key(KEY_X))
            #expect(code(ev) == KEY_X && !hasCmd(ev), "x in another app is x")
        }

        @Test func commandGOpensThePathBoxOnce() async {
            let g = PressGuard(), fk = FinderKeys()
            g.finderKeys = fk
            var opened = 0
            pathKeyHandler = { opened += 1 }
            defer { pathKeyHandler = nil; features.pathKey = true }
            let held = key(KEY_G, flags: .maskCommand)
            held.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
            #expect(g.handle(.keyDown, key(KEY_G, flags: .maskCommand)) != nil, "typing a name, or another app")
            fk.inPicker = true
            #expect(g.handle(.keyDown, key(KEY_G, flags: .maskCommand)) == nil, "an open or save window")
            await MainActor.run {}
            #expect(opened == 1)
            opened = 0
            fk.inPicker = false
            fk.remapNow = true
            #expect(g.handle(.keyDown, key(KEY_G, flags: [.maskCommand, .maskShift])) != nil, "Finder's own Go to Folder")
            #expect(g.handle(.keyDown, key(KEY_G)) != nil, "a letter that finds a file")
            #expect(g.handle(.keyDown, key(KEY_G, flags: .maskCommand)) == nil && g.handle(.keyDown, held) == nil)
            features.pathKey = false
            #expect(g.handle(.keyDown, key(KEY_G, flags: .maskCommand)) != nil, "switched off")
            await MainActor.run {}
            #expect(opened == 1)
        }

        // ⌘G opens the path box in an open or save window; Return and Delete must still know its list from its text fields.
        @Test func findsTheOpenOrSaveWindow() {
            let list = AXUIElementCreateApplication(1), area = AXUIElementCreateApplication(2), window = AXUIElementCreateApplication(3), app = AXUIElementCreateApplication(4)
            func find(_ focused: String, id: String, anywhere: Bool = false) -> FilePicker? {
                pickerWindow(list, in: app, anywhere: anywhere) { el, name in
                    switch name {
                    case kAXRoleAttribute: return (CFEqual(el, list) ? focused : CFEqual(el, area) ? kAXScrollAreaRole : kAXSheetRole) as CFString
                    case kAXParentAttribute: return focused == kAXListRole ? (CFEqual(el, list) ? area : window) : nil
                    // macOS 27.4: a text field there doesn't say which window it is in (no top-level element), but the app does.
                    case kAXFocusedWindowAttribute: return CFEqual(el, app) ? window : nil
                    default: return CFEqual(el, window) ? id as CFString : nil
                    }
                }?.kind
            }
            #expect(find(kAXListRole, id: "open-panel") == .open && find(kAXTextFieldRole, id: "save-panel") == .save)
            #expect(find(kAXListRole, id: "main") == nil && find(kAXTextFieldRole, id: "main") == nil, "any other window")
            #expect(find(kAXButtonRole, id: "open-panel") == nil, "Return on a button stays Return")
            #expect(find(kAXButtonRole, id: "open-panel", anywhere: true) == .open && find(kAXButtonRole, id: "main", anywhere: true) == nil, "the path box finds it from there too")
        }

        // Held ⌘X: Finder copying again would change the clipboard, which ends the cut.
        @Test func heldCutReachesFinderOnce() {
            let g = PressGuard(), fk = FinderKeys()
            g.finderKeys = fk
            fk.remapNow = true
            func held(_ code: Int64, flags: CGEventFlags = []) -> CGEvent {
                let ev = key(code, flags: flags)
                ev.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
                return ev
            }
            #expect(g.handle(.keyDown, key(KEY_X, flags: .maskCommand)).map(code) == copyKeycode)
            #expect(g.handle(.keyDown, held(KEY_X, flags: .maskCommand)) == nil, "the repeat is dropped")
            #expect(g.handle(.keyUp, key(KEY_X, down: false, flags: .maskCommand)).map(code) == copyKeycode, "its key-up still matches")
            _ = g.handle(.keyDown, key(KEY_DELETE))
            #expect(g.handle(.keyDown, held(KEY_DELETE)).map(code) == backKeycode, "held Delete keeps going back")
            #expect(g.handle(.keyDown, held(0)).map(code) == 0, "other held keys repeat as usual")
        }

        // After a slow answer TouchSnap forgets Finder. It then waited up to 5 s before it looked again, and Return renamed.
        @Test func asksFinderAgainRightAfterASlowAnswer() {
            let fk = FinderKeys()
            #expect(fk.finder() != nil)
            fk.app = nil
            #expect(fk.finder() != nil)
        }

        // Spotlight over an upload window: the file list keeps its focus there, so the
        // remembered answer must still check for a launcher, or Delete can't erase in Spotlight.
        @Test func launcherOverAFilePicker() {
            let fk = FinderKeys(), list = AXUIElementCreateApplication(1), other = AXUIElementCreateApplication(2)
            var asked = 0, launcher = false
            func now(_ el: AXUIElement) -> FilePicker? {
                fk.pickerPanel(focused: el, find: { _ in asked += 1; return .open }, launcherOpen: { launcher })
            }
            #expect(now(list) == .open)
            launcher = true
            #expect(now(list) == nil, "launcher opened over the same list")
            launcher = false
            #expect(now(list) == .open && asked == 1, "closed again, still from memory")
            launcher = true
            #expect(now(other) == nil)
            launcher = false
            #expect(now(other) == .open && asked == 2)
        }

        // One slow answer used to be remembered: Return and Delete stayed off in that window.
        @Test func aBusyUploadWindowIsAskedAgain() {
            let fk = FinderKeys(), list = AXUIElementCreateApplication(1)
            var slow = true
            func now() -> FilePicker? { fk.pickerPanel(focused: list, find: { _ in fk.busy = slow; return slow ? nil : .open }, launcherOpen: { false }) }
            #expect(now() == nil)
            slow = false
            #expect(now() == .open)
        }

        /// Asked off the main thread about our own window, SwiftUI stopped the app: a tap there crashed it.
        @Test func ourOwnWindowIsAskedAboutOnTheMainThread() async {
            func onMain(ours: Bool) async -> Bool {
                await withCheckedContinuation { c in
                    DispatchQueue.global().async {
                        // nil: the main thread was busy (a slow CI Mac), which says nothing about where it asks.
                        var main: Bool?
                        while main == nil { main = askAbout(.zero, fallback: nil, ourWindow: { _ in ours }) { Thread.isMainThread } }
                        c.resume(returning: main!)
                    }
                }
            }
            #expect(await onMain(ours: true))
            #expect(await !onMain(ours: false), "other apps can be slow: never on the main thread")
        }

        @Test func permissionTakenAway() {
            var w = TrustWatch(), asked = 0
            func trusted(_ says: Bool, fresh: Bool?) -> Bool { w.trusted(says, fresh: { asked += 1; return fresh }) }
            #expect(trusted(true, fresh: true) && asked == 0, "no process started without a reason")
            #expect(!trusted(false, fresh: true), "switched off")
            #expect(trusted(true, fresh: true), "switched on again")
            // Removed from the list: AXIsProcessTrusted still says yes.
            w.recheck()
            #expect(trusted(true, fresh: true), "the news can come before the change")
            #expect(!trusted(true, fresh: false))
            #expect(!trusted(true, fresh: true), "stays lost; the engine restarts the app when it's back")
            w = TrustWatch()
            w.recheck()
            asked = 0
            for _ in 0..<5 { #expect(trusted(true, fresh: nil), "can't tell: keep going") }
            #expect(asked == 3, "asks three times, not for ever")
        }

        @Test func aTapMacOSTurnedOffChecksThePermission() {
            for type in [CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput] {
                let g = PressGuard()
                _ = g.handle(type, key(0))
                #expect(g.turnedOff)
            }
        }

        // Upload and save windows in other apps: Delete goes back in both; Return opens
        // the folder in open windows only (in a save window it must still save). No cut there.
        @Test func filePickerKeys() {
            let fk = FinderKeys()
            #expect(MemoryLayout.size(ofValue: fk.pickerNow) == 1, "two threads share it: text freed while the other reads it crashes the app")
            fk.pickerNow = .open
            var ev = fk.handle(.keyDown, key(KEY_RETURN))
            #expect(code(ev) == KEY_DOWN_ARROW && hasCmd(ev), "Return in an open window -> Cmd+Down")
            _ = fk.handle(.keyUp, key(KEY_RETURN, down: false))
            ev = fk.handle(.keyDown, key(KEY_DELETE))
            #expect(code(ev) == KEY_LEFT_BRACKET && hasCmd(ev), "Delete -> Cmd+[ (Back)")
            _ = fk.handle(.keyUp, key(KEY_DELETE, down: false))
            ev = fk.handle(.keyDown, key(KEY_X, flags: .maskCommand))
            #expect(code(ev) == KEY_X, "⌘X is not a file cut in a picker")

            fk.pickerNow = .save
            ev = fk.handle(.keyDown, key(KEY_RETURN))
            #expect(code(ev) == KEY_RETURN && !hasCmd(ev), "Return in a save window still saves")
            ev = fk.handle(.keyDown, key(KEY_DELETE))
            #expect(code(ev) == KEY_LEFT_BRACKET && hasCmd(ev), "Delete goes back in a save window too")
            _ = fk.handle(.keyUp, key(KEY_DELETE, down: false))

            fk.pickerNow = nil
            ev = fk.handle(.keyDown, key(KEY_DELETE))
            #expect(code(ev) == KEY_DELETE && !hasCmd(ev), "a list in any other window is untouched")
        }

        // Cut A, then ⌘C on B and ⌘V at once: the ⌘C must pause the cut inside the
        // tap, before the ⌘V arrives, or the ⌘V moves B instead of copying it.
        @Test func commandCPausesTheCutBeforeCommandV() {
            let fk = FinderKeys()
            fk.remapNow = true
            cutPending = true
            defer { cutPending = false }
            var ev = fk.handle(.keyDown, key(KEY_C, flags: .maskCommand))
            #expect(code(ev) == KEY_C && hasCmd(ev), "⌘C reaches Finder as ⌘C")
            #expect(!cutPending, "the cut is paused at once")
            _ = fk.handle(.keyUp, key(KEY_C, down: false, flags: .maskCommand))
            ev = fk.handle(.keyDown, key(KEY_V, flags: .maskCommand))
            #expect(code(ev) == KEY_V && !ev.flags.contains(.maskAlternate), "the quick ⌘V stays a copy")
        }

        @Test func spotlightOverFinder() {
            #expect(FinderKeys.decide(frontmost: { true }, launcherOpen: { false }, focusedRole: { "AXList" }),
                    "Finder file view focused -> remap")
            #expect(!FinderKeys.decide(frontmost: { true }, launcherOpen: { true }, focusedRole: { "AXList" }),
                    "Spotlight over Finder -> no remap")
            #expect(!FinderKeys.decide(frontmost: { true }, launcherOpen: { false }, focusedRole: { "AXTextField" }),
                    "renaming / search box -> no remap")
            // The Desktop is an AXGroup whose subrole is AXDesktop (seen on macOS 27).
            #expect(FinderKeys.decide(frontmost: { true }, launcherOpen: { false }, focusedRole: { "AXDesktop" }),
                    "Desktop focused -> remap")
            #expect(!FinderKeys.decide(frontmost: { true }, launcherOpen: { false }, focusedRole: { "AXGroup" }),
                    "any other group -> no remap")
            // The real window-list check runs and, with no launcher open, says so quickly.
            let start = DispatchTime.now().uptimeNanoseconds
            #expect(FinderKeys.launcherOpen() == false, "launcher check: nothing open")
            #expect(DispatchTime.now().uptimeNanoseconds - start < 50_000_000, "launcher check is fast (<50 ms)")
        }

        /// Quitting stops the guard on the main thread while the supervisor does too, and the tap still reads from it.
        @Test func stoppedByTwoThreadsAtOnce() {
            let pg = PressGuard()
            for _ in 0..<5000 {
                pg.port = CFMachPortCreate(nil, { _, _, _, _ in }, nil, nil)
                pg.finderKeys = FinderKeys()
                DispatchQueue.concurrentPerform(iterations: 3) { i in
                    if i < 2 { pg.stop() } else { _ = pg.finderKeys?.busy }
                }
            }
            #expect(pg.port == nil && pg.finderKeys == nil)
        }

        @Test func slowTapCutoff() {
            // One timeout re-arms, a second within the window gives up.
            let pg = PressGuard()
            pg.finderKeys = FinderKeys()
            var enabled: [Bool] = []
            env.tapEnable = { _, on in enabled.append(on) }
            let dummy = CGEvent(source: nil)!
            _ = pg.handle(.tapDisabledByTimeout, dummy)
            #expect(enabled == [true] && !pg.failed, "first timeout re-enables the tap")
            _ = pg.handle(.tapDisabledByTimeout, dummy)
            #expect(enabled == [true] && pg.failed, "second timeout leaves it off")
            pg.recover()
            #expect(pg.finderKeys == nil && pg.port == nil && !pg.failed && !features.finderKeys,
                    "recover turns Finder keys off first")
            #expect(pg.keysPaused, "and says so, for the menu")
            pg.failed = true
            pg.recover()
            #expect(pg.retryAt > env.monotonic() + 60, "then pauses the press guard")
        }

        @Test func failedRecreationsAreCounted() {
            // Tap can't be recreated: counted, so the supervisor can relaunch.
            let pg = PressGuard()
            env.tapCreate = { _, _ in nil }
            pg.everWorked = true
            for _ in 0..<TAP_RECREATE_FAILURES_BEFORE_RESTART { pg.start() }
            #expect(pg.createFailures == TAP_RECREATE_FAILURES_BEFORE_RESTART && pg.everWorked)
        }

        // A selection tool holds the tap's press; a firm press right after landing
        // again must not add a second button-down (users press 80-150 ms in).
        @Test func pressGuardDuringHeldTap() {
            let f = Fake()
            let g = f.install()
            f.overlay = true
            f.frames(g, 1, 0.08); f.btn = true; f.gap(0.1)
            f.raw(g, [ONE, ONE])  // finger back down, not moved yet
            #expect(g.heldTapPos != nil)
            let pg = PressGuard()
            let realDown = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                   mouseCursorPosition: .zero, mouseButton: .left)!
            #expect(anyDragActive(), "press guard active while a tap is held")
            #expect(pg.handle(.leftMouseDown, realDown) == nil, "physical press during a held tap swallowed")
            g.reset()
            #expect(!anyDragActive(), "clicks pass again once the hold ends")
        }
        @Test func heldTapReleasedByTimerFreesThePressGuard() {
            let f = Fake()
            let g = f.install()
            f.overlay = true
            f.frames(g, 1, 0.08); f.gap(0.3); f.fireTimers()
            #expect(f.ev == ["Ldown1", "Lup1"])
            #expect(!anyDragActive(), "a real click right after must pass")
        }
        /// Safari ends a drag at the first move that says no button is down.
        @Test func strayMovesBecomeDragMoves() {
            let f = Fake()
            let g = f.install()
            var log: [String] = []
            env.dragMoves = { log.append($0 ? "listen" : "stop") }
            let post = env.post
            env.post = { type, p, b, c, d in
                if type == .leftMouseDown { log.append("down") }
                post(type, p, b, c, d)
            }
            f.frames(g, 1, 0.08)
            #expect(strayMove().type == .mouseMoved && log == ["down"], "after a plain tap moves stay moves")
            f.gap(0.1)
            f.raw(g, Array(repeating: ONE, count: 14))
            f.cur.x += 30
            f.raw(g, [ONE])
            #expect(g.isDragging && log == ["down", "listen", "down"], "listening before the press")
            #expect(anyDragActive())
            #expect(strayMove().type == .leftMouseDragged && strayMove().getIntegerValueField(.mouseEventClickState) == 1)
            g.reset()
            #expect(strayMove().type == .mouseMoved && log.last == "stop")
        }
        private func strayMove() -> CGEvent {
            dragMove(.mouseMoved, CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: .zero, mouseButton: .left)!)
        }
        /// On the Desktop and in Mission Control the button is down since the first tap: there moves stay as they are.
        @Test func aHeldTapsDragLeavesMovesAlone() {
            let f = Fake()
            let g = f.install()
            var listened = false
            env.dragMoves = { if $0 { listened = true } }
            f.overlay = true
            f.frames(g, 1, 0.08); f.gap(0.1)
            f.raw(g, [ONE, ONE])
            f.cur.x += 30
            f.raw(g, [ONE])
            #expect(g.isDragging && !listened)
        }
        @Test func pressGuardDuringDrag() {
            let f = Fake()
            let g = f.install()
            f.frames(g, 1, 0.08); f.gap(0.1)
            f.raw(g, Array(repeating: ONE, count: 14))
            f.cur.x += 30
            f.raw(g, [ONE])  // drag in progress, finger still down
            #expect(g.isDragging)
            let pg = PressGuard()
            let realDown = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                   mouseCursorPosition: .zero, mouseButton: .left)!
            let realUp = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                                 mouseCursorPosition: .zero, mouseButton: .left)!
            #expect(anyDragActive(), "press guard active during a live drag")
            #expect(pg.handle(.leftMouseDown, realDown) == nil, "physical press during tap-drag swallowed")
            #expect(pg.handle(.leftMouseUp, realUp) == nil, "and its release")
            realDown.setIntegerValueField(.eventSourceUserData, value: SYNTHETIC_TAG)
            #expect(pg.handle(.leftMouseDown, realDown) != nil, "our own clicks always pass")

            // The tap must never take the state lock (deadlock with the touch thread).
            stateLock.lock()
            let done = DispatchSemaphore(value: 0)
            DispatchQueue.global().async { _ = anyDragActive(); done.signal() }
            #expect(done.wait(timeout: .now() + 1) == .success, "press guard check takes no lock")
            stateLock.unlock()

            let real = env.monotonic
            env.monotonic = { real() + 0.5 }
            #expect(!anyDragActive(), "press guard lets clicks through once frames stop")
            g.reset()
        }

        @Test func staleDragReleased() {
            let f = Fake()
            let g = f.install()
            f.frames(g, 1, 0.08); f.gap(0.1)
            f.raw(g, Array(repeating: ONE, count: 40))  // held still = press
            #expect(g.isDragging)
            f.ev.removeAll()
            stateLock.lock(); gestures = [UnsafeMutableRawPointer(bitPattern: 1)!: g]; stateLock.unlock()
            reattachRequested = false
            let real = env.monotonic
            env.monotonic = { real() + 0.5 }
            endStaleTouches()
            #expect(g.isDragging && f.ev.isEmpty, "touch not ended while frames are only briefly late")
            env.monotonic = { real() + 2 }
            endStaleTouches()
            #expect(!g.isDragging && !g.touching && f.ev == ["Lup1"], "stale drag released (button up posted)")
            #expect(reattachRequested)
            reattachRequested = false
            stateLock.lock(); gestures = [:]; stateLock.unlock()
        }

        /// Measured: the trackpad can stop sending data under a resting finger and start again as it lifts.
        @Test func restingFingerIsNoTapAfterSilence() {
            let f = Fake()
            var g = f.install()
            func down(_ state: Int32) {
                for _ in 0..<3 { f.feed(g, [fingertip(state: state)]); f.gap(0.01) }
                f.feed(g, [])
            }
            for (state, clicks) in [(Int32(4), [String]()), (3, TAP)] {
                f.raw(g, [ONE])
                stateLock.lock(); gestures = [UnsafeMutableRawPointer(bitPattern: 1)!: g]; stateLock.unlock()
                let real = env.monotonic
                env.monotonic = { real() + 2 }
                endStaleTouches()
                env.monotonic = real
                g = Gestures()  // reattached
                f.ev.removeAll()
                down(state)
                #expect(f.ev == clicks, "finger seen first in state \(state)")
                f.gap(1); f.ev.removeAll()
                down(4)
                #expect(f.ev == TAP, "later taps click")
                f.gap(1)
            }
            reattachRequested = false
            stateLock.lock(); gestures = [:]; stateLock.unlock()
        }

        /// The Finder keys start after the search for a trackpad: on a Mac without one they came 30 s late.
        @Test func aMacWithoutATrackpadIsNotKeptWaiting() {
            let start = Date()
            #expect(!startDevices(find: { [] as CFArray }))
            #expect(Date().timeIntervalSince(start) < 1)
        }

        @Test func deadHandleDetection() {
            let mono = env.monotonic()
            reattachRequested = false
            lastFrameAny = mono
            env.secondsSincePointerInput = { 0.1 }
            #expect(needsReattach(mono, 0) == nil, "frames flowing = no reattach")
            lastFrameAny = mono - 5
            #expect(needsReattach(mono, 0) != nil, "cursor moving, no frames = reattach")
            #expect(needsReattach(mono, mono + 30) == nil, "backoff respected")
            env.secondsSincePointerInput = { 60 }
            #expect(needsReattach(mono, 0) == nil, "idle, no frames = no reattach")
            reattachRequested = true
            #expect(needsReattach(mono, mono + 30) != nil, "frames died mid-touch = reattach")
            reattachRequested = false
        }

        @Test func droppedPostDetection() {
            let pc = PostCheck()
            let t0 = env.monotonic()
            pc.posted = t0; pc.seen = t0 + 0.01
            #expect(!pc.dropped(now: t0 + 1) && pc.misses == 0, "click seen by the tap = fine")
            pc.posted = t0 + 2
            #expect(!pc.dropped(now: t0 + 3) && pc.misses == 1, "one missed click = not yet")
            pc.posted = t0 + 4
            #expect(pc.dropped(now: t0 + 5), "two missed in a row = restart")
            pc.posted = t0 + 6; pc.seen = t0 + 6.01; pc.misses = 1
            #expect(!pc.dropped(now: t0 + 7) && pc.misses == 0, "a seen click resets the count")
            pc.posted = t0 + 8
            #expect(!pc.dropped(now: t0 + 8.2) && pc.posted == t0 + 8, "not judged before 0.5 s")
        }

        private func mouse(_ type: CGEventType) -> CGEvent {
            let ev = CGEvent(mouseEventSource: nil, mouseType: type,
                             mouseCursorPosition: CGPoint(x: 100, y: 100), mouseButton: .left)!
            ev.flags = []
            return ev
        }

        @Test func twoFingerPhysicalPressBecomesControlClick() {
            let g = PressGuard()
            activeTouchFingers = 2
            defer { activeTouchFingers = 0; g.controlClickUntil = 0 }
            let down = g.handle(.leftMouseDown, mouse(.leftMouseDown))
            #expect(down != nil && down!.flags.contains(.maskControl), "two-finger press becomes Control+click")
            #expect(g.handle(.rightMouseDown, mouse(.rightMouseDown)) == nil, "native delayed right-down swallowed")
            activeTouchFingers = 0
            let up = g.handle(.leftMouseUp, mouse(.leftMouseUp))
            #expect(up != nil && up!.flags.contains(.maskControl), "matching release stays Control+click")
            let next = g.handle(.leftMouseDown, mouse(.leftMouseDown))
            #expect(next != nil && !next!.flags.contains(.maskControl), "next one-finger click is untouched")
        }

        @Test func clickSeenWhilePostingIsNotAMiss() {
            // Race: the tap can see our click before CGEventPost returns. That is
            // a hit, not a miss (this false alarm once caused a needless restart every few minutes).
            postCheck.posted = 0; postCheck.seen = 0; postCheck.misses = 0
            env.cgPost = { _ in postCheck.seen = env.monotonic() }
            for _ in 0..<3 {
                postMouseEvent(.leftMouseDown, .zero)
                _ = postCheck.dropped(now: env.monotonic() + 1)
            }
            #expect(postCheck.misses == 0)
        }
    }
}
