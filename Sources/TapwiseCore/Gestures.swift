import AppKit
import Foundation
import os

// The test runner has another bundle id, so its simulated failures stay out of the app's log.
let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "io.github.usmannoor90.Tapwise.tests", category: "engine")

// ---------------------------------------------------------------------------
// Tuning (seconds / screen points / fraction of trackpad size). Every value was
// measured on real touches; see the git history before changing one.
// ---------------------------------------------------------------------------
let TAP_MAX_DURATION = 0.30  // longest touch that still counts as a 1-finger tap (measured slow taps: 0.28 s)
let TAP_MAX_CURSOR_MOVE = 6.0  // px the cursor may move during a tap
// macOS keeps the cursor still for a tap even when the finger slides a little,
// so the cursor-move limit above is the real guard. Measured sloppy taps slide
// 3-8% of the pad; this limit only rejects outright swipes.
let TAP_MAX_FINGER_TRAVEL = 0.08
// The 2nd/3rd tap of a double/triple-tap tends to be sloppier (a small flick on
// the glass) while macOS still keeps the cursor still; allow more travel then.
let DOUBLE_TAP_MAX_FINGER_TRAVEL = 0.10
let DOUBLE_TAP_MAX_GAP = 0.38  // max time between taps for a double/triple click
let DOUBLE_TAP_MAX_SHIFT = 10.0  // px the cursor may move between those taps
// Tap, then touch down again within DRAG_ARM_WINDOW -> that touch is a
// tap-and-drag. Measured on a real trackpad: moving the cursor after a click
// never brings the finger back down sooner than 0.17 s, while a deliberate
// quick tap-tap-drag lands within 0.06-0.11 s. 0.14 s sits between them, so
// tapping something and moving the cursor never drags it. (Dragging without
// the quick rhythm: press the trackpad and drag, which is native and instant.)
let DRAG_ARM_WINDOW = 0.14
// While a tap is held in a selection tool, people take a moment
// before drawing, and a late touch can't drag anything by accident: allow more.
let HELD_ARM_WINDOW = 0.25
// A drag kept going by the keep-dragging key with no finger on the trackpad:
// how often the key is checked, and the longest such wait before it drops anyway.
let KEEP_DRAG_POLL_SECONDS = 0.02
let KEEP_DRAG_MAX_SECONDS = 30.0
let DRAG_START_MOVE = 6.0  // px of cursor movement that presses the button down (= tap wobble limit)
// macOS moves the pointer 0.2-2.7 ms after we get the trackpad frame (measured), and frames come every
// 8 ms. A drag's move waits this long, then reads where the pointer is.
let POINTER_SETTLE_SECONDS = 0.003
// Once an app has started to drag something out (a file), macOS carries it with its own moves. Over
// another app it handles one per screen refresh, about 120 a second, and its own nearly fill that:
// with ours on top the file trailed up to 1 s behind (measured). A few still tell apps that a drag is on.
let CARRIED_MOVE_SECONDS = 0.25
let MULTITOUCH_COOLDOWN = 0.35  // ignore 1-finger taps this long after 2+ fingers
let RIGHT_TAP_MAX_DURATION = 0.25  // longest 2-finger tap that right-clicks
let RIGHT_TAP_MAX_CENTROID_TRAVEL = 0.03  // how far the midpoint of the 2 fingers may move
// The trackpad often reports a phantom second contact for 1-2 frames as a
// finger lands. A touch counts as multi-finger only after this many frames
// (8 ms each) with 2+ contacts; a real two-finger tap shows 20-30.
let MULTI_MIN_FRAMES = 3
let TYPING_COOLDOWN = 0.30  // ignore taps this soon after a key press (palm guard)
// Palm rejection, from contacts recorded on a MacBook trackpad: fingertip taps
// measure size 0.5-1.3 and density 1.15-1.5. A palm measures size 1.6-10.5, and
// the faint edge of a palm density 0.05-0.21. Both made stray clicks. A finger hovering just above
// the pad beside a tap measured up to 0.30: it is no second finger. The lightest real one of a two-finger tap: 0.79.
let PALM_MIN_SIZE: Float = 1.5
let PALM_EDGE_MAX_DENSITY: Float = 0.5
// macOS numbers what it sees on the pad: 1 the thumb to 5 the little finger, higher the parts of a palm.
// A thumb lying flat gets a palm's number too, from its 3rd frame, though it is as small as a fingertip.
let LAST_FINGER: Int32 = 5
// While a finger is on the pad the trackpad reports ~125 frames a second. If
// they stop mid-touch (a system dialog grabbed input, the device reset), the
// lift will never arrive: after this long the touch is ended and any drag
// released, so the button can never stay stuck down.
let STALE_TOUCH_SECONDS = 1.0
// The press guard only swallows a real press if the drag got a frame this
// recently, i.e. a finger is verifiably still dragging.
let PRESS_GUARD_FRESH_SECONDS = 0.15
// The press guard's event tap sees every left-button down, our own included.
// If this many of our clicks in a row never pass through it, macOS is
// dropping what we post (seen in the wild: taps dead, process alive, fixed by
// a restart), so the app relaunches itself.
let MISSED_POSTS_BEFORE_RESTART = 2

let SYNTHETIC_TAG: Int64 = 0x1E57A9  // marks events we post, so the press guard ignores them
let MODIFIER_MASK: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]
// Held keys copied onto the events we post. macOS takes the modifier state from the
// last event, so a held key left out here would read as released (seen with fn).
let POSTED_FLAGS = MODIFIER_MASK.union(.maskSecondaryFn)

/// Switches and choices from the settings. Written on the main thread, read by the
/// touch thread (plain Bools and Doubles: a stale read for one frame is harmless).
public struct Features {
    public var tapToClick = true
    public var multiTap = true
    public var tapDrag = true
    public var rightClick = true
    public var finderKeys = true
    /// ⌘X / ⌘V move files in Finder (see FinderKeys.cutPaste).
    public var finderCut = true
    /// The "items cut" pill.
    public var cutPill = true
    /// The pill opens full size; off, it opens small and the user can enlarge it.
    public var cutPillFull = true
    /// Dragged files can wait here for a moment (see Shelf).
    public var shelf = false
    /// ShelfPlace, as a Choice stores it.
    public var shelfPlace = 0.0
    /// ⌘G in Finder opens the path box.
    public var pathKey = true
    public var pathReturn = 0.0, pathRows = 7.5, pathShows = 0.0
    /// How the shelf (and the ⌘X pill) and TouchSnap's own window look.
    var shelfLook = LookValues(), windowLook = LookValues(color: ShelfLook.none), pathLook = LookValues(color: ShelfLook.none)
    public var raiseDoubleClick = true
    /// A ripple on screen where you tap.
    public var tapRipple = false
    // How it looks (see Choice): sizes in points, times in seconds.
    public var rippleColor = 0.0, rippleStyle = 0.0, rippleSize = 60.0, rippleTime = 0.85, rippleWidth = 1.0, rippleStrength = 1.0
    // The user's choices (see Choice); the defaults are the measured values above.
    var dragWindow = DRAG_ARM_WINDOW
    var doubleTapGap = DOUBLE_TAP_MAX_GAP
    var typingGuard = TYPING_COOLDOWN
    /// CGEventFlags of the key that keeps a drag going after a lift; 0 = off.
    var keepDragKey = Double(CGEventFlags.maskSecondaryFn.rawValue)
    public init() {}
}

public var features = Features()

/// Everything the engine reads from or sends to the system, swappable in tests.
struct Env {
    var monotonic: () -> Double = { ProcessInfo.processInfo.systemUptime }
    var cursor: () -> CGPoint = { CGEvent(source: nil)?.location ?? .zero }
    var physicalButtonDown: () -> Bool = {
        CGEventSource.buttonState(.hidSystemState, button: .left)
            || CGEventSource.buttonState(.hidSystemState, button: .right)
    }
    var secondsSinceKeypress: () -> Double = {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
    }
    var keepDragKeyDown: () -> Bool = {
        let key = CGEventFlags(rawValue: UInt64(features.keepDragKey))
        return !key.isEmpty && CGEventSource.flagsState(.hidSystemState).contains(key)
    }
    /// Seconds since real (hardware) cursor movement or scrolling.
    var secondsSincePointerInput: () -> Double = {
        min(CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .mouseMoved),
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .scrollWheel))
    }
    var post: (CGEventType, CGPoint, CGMouseButton, Int64, CGPoint?) -> Void = postMouseEvent
    var postWithFlags: (CGEventType, CGPoint, CGMouseButton, Int64, CGPoint?, CGEventFlags) -> Void = postMouseEvent
    /// How long a tap here should hold its press in case a drag follows, 0 = not at all: a
    /// screen-selection tool covers this point, it is on the Desktop, or Mission Control is open.
    var holdTapAt: (CGPoint) -> Double = tapHoldTime
    var onDesktop: (CGPoint) -> Bool = { isDesktop(windowsOnScreen(), at: $0) }
    /// Asks, off the touch thread, whether what's at this point is already
    /// selected; answers later on the state lock (see Selection.swift).
    var askSelected: (CGPoint, @escaping (Bool) -> Void) -> Void = askSelectedAt
    /// Goes up when an app starts dragging something out. (0.8 µs a look.)
    var dragClipboard: () -> Int = { dragPasteboard.changeCount }
    /// Runs `fn` on the touch thread's lock after `seconds`.
    var after: (Double, @escaping () -> Void) -> Void = { seconds, fn in
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + seconds) {
            stateLock.lock(); defer { stateLock.unlock() }
            fn()
        }
    }
    var cgPost: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
    var tapCreate: (CGEventMask, UnsafeMutableRawPointer) -> CFMachPort? = { mask, refcon in
        CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                          eventsOfInterest: mask, callback: pressGuardCallback, userInfo: refcon)
    }
    var tapEnable: (CFMachPort?, Bool) -> Void = { port, on in
        if let port { CGEvent.tapEnable(tap: port, enable: on) }
    }
    /// Listens to the pointer's own moves while a drag is on (see dragMove).
    var dragMoves: (Bool) -> Void = { on in
        if let port = dragMovePort.wrappedValue { CGEvent.tapEnable(tap: port, enable: on) }
    }
}

var env = Env()
private let dragPasteboard = NSPasteboard(name: .drag)

/// macOS 27.3.1 can leave WindowServer's menu-tracking state stuck (pointer
/// confined to a small area, no menu drawn, Esc ignored) when a bare
/// rightMouseDown + rightMouseUp pair is posted back-to-back at .cghidEventTap.
/// A synthetic Control+left-click uses the same native secondary-click path as
/// a physical Control-click: instant, no selection change, no pointer trap.
public var activeTouchFingers = 0

func postControlClick(at loc: CGPoint) {
    env.postWithFlags(.leftMouseDown, loc, .left, 1, nil, .maskControl)
    env.postWithFlags(.leftMouseUp, loc, .left, 1, nil, .maskControl)
}

func postMouseEvent(_ type: CGEventType, _ loc: CGPoint, _ button: CGMouseButton = .left,
                    _ clickState: Int64 = 1, _ delta: CGPoint? = nil) {
    postMouseEvent(type, loc, button, clickState, delta, [])
}

func postMouseEvent(_ type: CGEventType, _ loc: CGPoint, _ button: CGMouseButton,
                    _ clickState: Int64, _ delta: CGPoint?, _ extraFlags: CGEventFlags) {
    guard let ev = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: loc, mouseButton: button)
    else { return }
    ev.setIntegerValueField(.mouseEventClickState, value: clickState)
    ev.setIntegerValueField(.eventSourceUserData, value: SYNTHETIC_TAG)
    // Carry held modifier keys so Cmd/Shift/Option/Ctrl + tap work like a click.
    ev.flags = CGEventSource.flagsState(.hidSystemState).intersection(POSTED_FLAGS).union(extraFlags)
    if let delta {
        ev.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.x.rounded()))
        ev.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.y.rounded()))
    }
    if type == .leftMouseDown {
        // Before posting: the tap thread can see the click before CGEventPost returns.
        postCheck.posted = env.monotonic()
    }
    env.cgPost(ev)
}

/// Selection tools put a see-through window over the whole screen, in front of
/// everything, far above normal windows (macOS screenshots: layer 1498, Claude:
/// 1000). The Dock (20) and the window manager (19) also keep full-screen
/// windows on screen, so only windows above pop-up menus (101) count.
let SELECTION_MIN_LAYER = 102
// shortcut: an app that keeps a full-screen window above layer 101 on screen all
// the time would make taps there finish 0.25 s later; add owners here if one turns up.
let SYSTEM_OWNERS: Set<String> = ["Dock", "WindowManager", "Window Server"]

func isSelectionOverlay(layer: Int, owner: String, bounds: CGRect, at p: CGPoint, screens: [CGRect]) -> Bool {
    layer >= SELECTION_MIN_LAYER && !SYSTEM_OWNERS.contains(owner)
        && bounds.contains(p) && screens.contains { bounds.contains($0) }
}

/// The Desktop: Finder's icon window, under every normal window. There a click
/// on one of several selected icons selects just that one as the button goes up,
/// so a tap-tap-drag would carry one file instead of all of them.
let DESKTOP_ICON_LAYER = Int(CGWindowLevelForKey(.desktopIconWindow))

/// True if the frontmost ordinary window at `p` is the Desktop. `windows` runs
/// front to back; panels, menus and see-through overlays (above layer 0) are skipped.
func isDesktop(_ windows: [(layer: Int, owner: String, bounds: CGRect)], at p: CGPoint) -> Bool {
    guard let w = windows.first(where: { $0.layer <= 0 && $0.bounds.contains(p) }) else { return false }
    return w.layer == DESKTOP_ICON_LAYER && w.owner == "Finder"
}

/// Mission Control and App Exposé: a click there picks a window and closes the view, so a
/// tap-tap-drag found nothing left to drag. While one is open (measured on macOS 27.4) the
/// window manager covers the screen at layer 19. Some Macs keep that window all the time, so a second
/// sign is needed: Mission Control's strip of desktops at layer 14, or Finder's Desktop window is gone
/// (App Exposé has no strip; in Mission Control the Desktop is sometimes gone and sometimes not).
/// Before macOS 27 the Dock covers the screen at layer 18 instead, only then (others measured it on
/// macOS 26). Its name isn't checked: macOS translates it.
let WINDOW_OVERVIEW_LAYER = 19, SPACES_STRIP_LAYER = 14, DOCK_OVERVIEW_LAYER = 18

func isWindowOverview(_ windows: [(layer: Int, owner: String, bounds: CGRect)], at p: CGPoint, screens: [CGRect]) -> Bool {
    guard let screen = screens.first(where: { $0.contains(p) }) else { return false }
    let covering = windows.filter { $0.bounds.contains(screen) }
    if covering.contains(where: { $0.layer == DOCK_OVERVIEW_LAYER }) { return true }
    guard covering.contains(where: { $0.layer == WINDOW_OVERVIEW_LAYER && $0.owner == "WindowManager" }) else { return false }
    return windows.contains { $0.layer == SPACES_STRIP_LAYER && $0.owner == "WindowManager" && screen.contains($0.bounds) }
        || !windows.contains { $0.layer == DESKTOP_ICON_LAYER && $0.owner == "Finder" && $0.bounds.contains(p) }
}

/// True if app `pid` has an ordinary window exactly the size of `display`: it's full screen.
func isFullScreen(_ windows: [(layer: Int, pid: Int32, bounds: CGRect)], pid: Int32, display: CGRect) -> Bool {
    windows.contains { $0.layer == 0 && $0.pid == pid && $0.bounds == display }
}

/// Is app `pid` full screen on the main display, on the desktop now on screen?
public func appIsFullScreen(_ pid: Int32) -> Bool {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    else { return false }
    let windows = list.compactMap { w -> (layer: Int, pid: Int32, bounds: CGRect)? in
        guard let layer = w[kCGWindowLayer as String] as? Int, let owner = w[kCGWindowOwnerPID as String] as? Int32,
              let d = w[kCGWindowBounds as String] as? NSDictionary, let b = CGRect(dictionaryRepresentation: d) else { return nil }
        return (layer, owner, b)
    }
    return isFullScreen(windows, pid: pid, display: CGDisplayBounds(CGMainDisplayID()))
}

private func windowsOnScreen() -> [(layer: Int, owner: String, bounds: CGRect)] {
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { w in
        guard let layer = w[kCGWindowLayer as String] as? Int,
              let d = w[kCGWindowBounds as String] as? NSDictionary,
              let b = CGRect(dictionaryRepresentation: d) else { return nil }
        return (layer, w[kCGWindowOwnerName as String] as? String ?? "", b)
    }
}

func tapHoldTime(_ p: CGPoint) -> Double {
    let windows = windowsOnScreen(), screens = activeDisplayBounds()
    if windows.contains(where: { isSelectionOverlay(layer: $0.layer, owner: $0.owner, bounds: $0.bounds, at: p, screens: screens) })
        || isDesktop(windows, at: p) { return HELD_ARM_WINDOW }
    // Only the usual tap-tap-drag rhythm: a tap there opens a window, and waiting longer felt slow.
    return isWindowOverview(windows, at: p, screens: screens) ? features.dragWindow : 0
}

private func activeDisplayBounds() -> [CGRect] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
    guard CGGetActiveDisplayList(16, &ids, &n) == .success else { return [] }
    return ids.prefix(Int(n)).map { CGDisplayBounds($0) }
}

/// Dropped-click self-check: did our last left-down reach the press guard tap?
final class PostCheck {
    var posted = 0.0, seen = 0.0, misses = 0, verified = false

    /// Called about once a second while the press guard tap is live. True once
    /// MISSED_POSTS_BEFORE_RESTART of our clicks in a row never reached it.
    func dropped(now: Double) -> Bool {
        let posted = self.posted, seen = self.seen
        if posted != 0 && now - posted > 0.5 {
            self.posted = 0
            if seen >= posted && !verified {
                verified = true
                log.info("click path verified: macOS receives the clicks TouchSnap posts")
            }
            misses = seen >= posted ? 0 : misses + 1
        }
        return misses >= MISSED_POSTS_BEFORE_RESTART
    }
}

let postCheck = PostCheck()

/// Monotonic time of the latest frame of a live drag, 0 when none. Read by the
/// event tap without any lock: the touch thread may hold the state lock while it
/// waits on the window server, which is itself waiting for the tap to answer.
var dragFrameMono = 0.0

/// What the last gesture was, for the menu ("last: double-click 3 s ago").
/// Plain words written by the touch thread, read by the menu.
public enum GestureKind: Int { case none, click, doubleClick, tripleClick, drag, rightClick }
var lastGestureKind = GestureKind.none
var lastGestureMono = 0.0
/// Told about each gesture and where the pointer is. Called on the touch thread, so return at once.
public var onGesture: ((GestureKind, CGPoint) -> Void)?

func recordGesture(_ kind: GestureKind) {
    lastGestureKind = kind
    lastGestureMono = env.monotonic()
    onGesture?(kind, env.cursor())
}

func anyDragActive() -> Bool {
    let t = dragFrameMono
    return t != 0 && env.monotonic() - t < PRESS_GUARD_FRESH_SECONDS
}

// Raw finger record from MultitouchSupport (96 bytes, checked by a test).
struct MTPoint { var x: Float = 0, y: Float = 0 }
struct MTVector { var position = MTPoint(), velocity = MTPoint() }
struct MTFinger {
    var frame: Int32 = 0
    var timestamp: Double = 0
    var identifier: Int32 = 0
    var state: Int32 = 0
    var fingerId: Int32 = 0
    var handId: Int32 = 0
    var normalized = MTVector()  // 0.0-1.0 position on the glass
    var size: Float = 0
    var zero1: Int32 = 0
    var angle: Float = 0
    var majorAxis: Float = 0
    var minorAxis: Float = 0
    var mm = MTVector()
    var zero2: (Int32, Int32) = (0, 0)
    var density: Float = 0
}

/// One contact on the pad, from the moment it came.
private struct Contact {
    let since: Double  // first seen, often still above the glass
    let start: MTPoint
    var size: Float = 0, density: Float = 0  // the largest it got, and how hard it pressed
    var label: Int32 = 0  // what macOS takes it for (see LAST_FINGER)
    var frames = 0  // seen as a fingertip
}

func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
    ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
}

// ---------------------------------------------------------------------------
// Gesture state machine (one instance per trackpad)
// ---------------------------------------------------------------------------
final class Gestures {
    var lastTapUpTime = 0.0
    var lastTapPos: CGPoint?
    var clickCount = 0
    var lastMultitouchTime = 0.0
    var isDragging = false { didSet { if !isDragging { env.dragMoves(false) } } }
    /// When the finger lifted from a drag the keep-dragging key holds; nil while a finger is down.
    var carriedSince: Double?
    /// A tap in a selection tool: the button is down, its release waits until
    /// it's clear no drag follows (see heldTap tests).
    var heldTapPos: CGPoint?
    /// Where and when the last click's button went up. On the Desktop, Finder lets go of a file at once when its
    /// drag begins less than a double-click's time after a click on it: 77 of 77 up to 0.475 s, 0 of 10 from 0.501 s
    /// (macOS 27.4, real presses too, not in Finder's windows). So a second tap there waits, and so does a drag's press.
    var lastClick: (pos: CGPoint, end: Double)?
    var waitingTapPos: CGPoint?
    var heldWindow = 0.0  // how soon a touch must follow the tap to drag
    var lastDragPos = CGPoint.zero
    private var lastCarriedMove = 0.0
    private var dragClipboardAtPress = 0
    var lastFrameMono = 0.0  // monotonic time of the latest frame

    var touching = false
    var maxFingers = 0
    var touchStartTime = 0.0
    var touchStartPos: CGPoint?
    var dragStartPos: CGPoint?
    private var contacts: [Int32: Contact] = [:]  // everything on the pad now
    private var tips: [Int32: Contact] = [:]  // the fingertips of this touch
    var maxTravel = 0.0
    var multiFrames = 0  // frames seen with 2+ fingertips
    var centroidStart: (Double, Double)?
    var maxCentroidTravel = 0.0
    var physicalClick = false  // trackpad was pressed during this touch
    var typing = false  // touch began right after a key press
    var touchSerial = 0  // counts touches, so a late answer can't land on the next one
    var selectedUnderTouch = false

    func resetTouch() {
        touching = false
        maxFingers = 0
        touchStartTime = 0
        touchStartPos = nil
        dragStartPos = nil
        tips.removeAll(keepingCapacity: true)
        maxTravel = 0
        multiFrames = 0
        centroidStart = nil
        maxCentroidTravel = 0
        physicalClick = false
        typing = false
        selectedUnderTouch = false
    }

    func forgetTaps() {
        lastTapUpTime = 0
        lastTapPos = nil
        clickCount = 0
    }

    /// Sends the held tap's release or the waiting tap, if any.
    func releaseHeldTap() {
        if let pos = waitingTapPos {
            waitingTapPos = nil
            env.post(.leftMouseDown, pos, .left, Int64(clickCount), nil)
            env.post(.leftMouseUp, pos, .left, Int64(clickCount), nil)
            lastClick = (pos, env.monotonic())
        }
        if let pos = heldTapPos {
            heldTapPos = nil
            lastClick = (pos, env.monotonic())
            if !isDragging { dragFrameMono = 0 }
            env.post(.leftMouseUp, pos, .left, 1, nil)
        }
    }

    /// Never leave the left button stuck down.
    func releaseDrag() {
        releaseHeldTap()
        if isDragging {
            env.post(.leftMouseUp, env.cursor(), .left, 1, nil)
            isDragging = false
            carriedSince = nil
            dragFrameMono = 0
            log.debug("drag released")
        }
    }

    /// Drops a carried drag once its key is released (or held for too long).
    private func checkCarried() {
        guard let since = carriedSince else { return }  // a finger is back, or already dropped
        if env.keepDragKeyDown() && env.monotonic() - since < KEEP_DRAG_MAX_SECONDS {
            env.after(KEEP_DRAG_POLL_SECONDS) { [weak self] in self?.checkCarried() }
        } else {
            releaseDrag()
            forgetTaps()
            recordGesture(.drag)
        }
    }

    func reset() {
        releaseDrag()
        resetTouch()
    }

    /// `now` is the trackpad's own frame timestamp (seconds, 125 Hz). Using it
    /// instead of the wall clock keeps tap durations and gaps correct even when
    /// a busy system delivers the frames to us late.
    func onFrame(_ all: UnsafeBufferPointer<MTFinger>, now: Double) {
        lastFrameMono = env.monotonic()
        let fingers = fingertips(all, now), n = fingers.count
        if n > 0 {
            trackTravel(fingers)
            if fingers.filter({ (contacts[$0.identifier]?.density ?? 0) >= PALM_EDGE_MAX_DENSITY }).count > 1 { multiFrames += 1 }
            // A brief phantom second contact counts as one finger.
            let effective = (n == 1 || multiFrames >= MULTI_MIN_FRAMES) ? n : 1
            activeTouchFingers = effective
            if !touching {
                touchBegan(effective, fingers.compactMap { contacts[$0.identifier]?.since }.min() ?? now)
                // Already down (state 4) when data comes back: a finger that was resting, not a tap. 65 measured touches all began in 1-3.
                if wentSilent && fingers[0].state >= 4 { touchStartTime = 0 }
                wentSilent = false
            } else { touchMoved(effective, now) }
            // A real press is handled entirely by macOS; we must not add a
            // second click (that would toggle checkboxes twice, etc.).
            // Our own held or dragging press also reads as the button being down.
            // Two-finger physical clicks are converted to Control+click in
            // PressGuard (real button events, so no button-state desync).
            if !isDragging && heldTapPos == nil && !physicalClick && env.physicalButtonDown() {
                physicalClick = true
                dragStartPos = nil
                waitingTapPos = nil  // pressed to drag: nothing to open
                log.debug("physical click, leaving it to macOS")
            }
        } else if touching {
            activeTouchFingers = 0
            // Its contact is still on the pad, so it turned out to be a palm; or it was only the faint edge of one.
            touchEnded(now, palm: all.contains { tips[$0.identifier] != nil }
                || tips.values.allSatisfy { $0.density < PALM_EDGE_MAX_DENSITY })
        }
        // A held tap is a drag waiting to start: the press guard covers it too.
        if isDragging || heldTapPos != nil { dragFrameMono = lastFrameMono }
    }

    /// The contacts that are fingertips. The rest of the hand may lie on the pad: it doesn't tap, and it is no second finger.
    private func fingertips(_ all: UnsafeBufferPointer<MTFinger>, _ now: Double) -> [MTFinger] {
        var seen: [Int32: Contact] = [:]
        let fingers = all.filter { f in
            var c = contacts[f.identifier] ?? Contact(since: now, start: f.normalized.position)
            c.size = max(c.size, f.size)
            c.density = max(c.density, f.density)
            if f.state < 5 && f.fingerId > 0 { c.label = f.fingerId }  // 5-7: lifting, often without a label
            let tip = c.size <= PALM_MIN_SIZE && c.label <= LAST_FINGER
                || isDragging && c.frames >= MULTI_MIN_FRAMES  // the finger that drags, however flat it gets
            if tip {
                c.frames += 1
                tips[f.identifier] = c
            } else if tips.count > 1, tips.removeValue(forKey: f.identifier) != nil {
                multiFrames = 0  // a palm that landed beside a finger, not this touch's own contact; the next one starts counting afresh
            }
            seen[f.identifier] = c
            return tip
        }
        contacts = seen
        return fingers
    }

    private func trackTravel(_ fingers: [MTFinger]) {
        var cx = 0.0, cy = 0.0
        for f in fingers {
            let fx = Double(f.normalized.position.x), fy = Double(f.normalized.position.y)
            cx += fx
            cy += fy
            if let start = tips[f.identifier]?.start {
                maxTravel = max(maxTravel, distance(CGPoint(x: fx, y: fy), CGPoint(x: Double(start.x), y: Double(start.y))))
            }
        }
        if fingers.count > 1 {
            // Midpoint travel: immune to the trackpad swapping finger IDs,
            // which makes per-finger travel jump by the finger spacing.
            cx /= Double(fingers.count)
            cy /= Double(fingers.count)
            if let s = centroidStart {
                let d = ((cx - s.0) * (cx - s.0) + (cy - s.1) * (cy - s.1)).squareRoot()
                maxCentroidTravel = max(maxCentroidTravel, d)
            } else {
                centroidStart = (cx, cy)
            }
        }
    }

    /// `now` is when the finger was first seen, a moment ago if it looked like a palm at first.
    private func touchBegan(_ n: Int, _ now: Double) {
        touching = true
        maxFingers = n
        touchStartTime = now
        touchStartPos = env.cursor()
        typing = env.secondsSinceKeypress() < features.typingGuard
        touchSerial += 1
        if isDragging {  // the next stroke of a carried drag
            carriedSince = nil
            return
        }
        if features.tapToClick && features.tapDrag && n == 1, let p = touchStartPos {
            // Asked now so the answer is in before the finger lifts; a late one is ignored.
            let serial = touchSerial
            env.askSelected(p) { [weak self] sel in
                guard let self, self.touching, self.touchSerial == serial else { return }
                self.selectedUnderTouch = sel
            }
        }
        if features.tapToClick && features.tapDrag
            && n == 1
            && (clickCount == 1 || waitingTapPos != nil)  // no drag right after a double-click
            && !typing
            && now > lastTapUpTime  // not a hand that rested there during the tap
            && (now - lastTapUpTime) < heldWindow
            && (now - lastMultitouchTime) > MULTITOUCH_COOLDOWN {
            dragStartPos = touchStartPos
        }
    }

    private func touchMoved(_ n: Int, _ now: Double) {
        maxFingers = max(maxFingers, n)
        if n > 1 {
            // Scroll / multi-finger gesture: cancel any tap-drag in progress.
            lastMultitouchTime = now
            releaseDrag()
            dragStartPos = nil
            forgetTaps()
        } else if maxFingers == 1 {
            if let start = dragStartPos, !isDragging {
                let elapsed = now - touchStartTime
                // Press the button once the finger actually moves, or is held
                // longer than a tap; lifting before that is the second tap of
                // a double-click.
                let here = env.cursor()
                if distance(here, start) > DRAG_START_MOVE || elapsed > TAP_MAX_DURATION {
                    if waitingTapPos != nil, let c = lastClick, env.monotonic() - c.end < MIN_DOUBLE_CLICK_TIME { return }
                    isDragging = true
                    lastDragPos = start
                    dragClipboardAtPress = env.dragClipboard()
                    lastCarriedMove = 0
                    if heldTapPos != nil {
                        heldTapPos = nil  // the tap's press becomes the drag's
                    } else {
                        dragFrameMono = lastFrameMono  // both before the press: not one stray move may follow it
                        env.dragMoves(true)
                        env.post(.leftMouseDown, start, .left, 1, nil)
                    }
                    if waitingTapPos != nil {  // the press put the pointer back at the file: on to the finger
                        waitingTapPos = nil
                        lastDragPos = here
                        env.post(.leftMouseDragged, here, .left, 1, CGPoint(x: here.x - start.x, y: here.y - start.y))
                    }
                    log.debug("drag started (\(Int(elapsed * 1000)) ms after landing)")
                }
            }
            if isDragging { env.after(POINTER_SETTLE_SECONDS) { [weak self] in self?.sendDragMove() } }
        }
    }

    /// Tells the app that the drag moved. It also puts the pointer where we say, so a place read too
    /// early, or sent again, would hold the pointer back.
    private func sendDragMove() {
        let cur = env.cursor(), now = env.monotonic()
        let carried = env.dragClipboard() != dragClipboardAtPress
        // The first one goes out at once: it opens our shelf.
        guard isDragging, cur != lastDragPos, !carried || now - lastCarriedMove >= CARRIED_MOVE_SECONDS else { return }
        if carried { lastCarriedMove = now }
        let delta = CGPoint(x: cur.x - lastDragPos.x, y: cur.y - lastDragPos.y)
        lastDragPos = cur
        env.post(.leftMouseDragged, cur, .left, 1, delta)
    }

    /// True if this touch is a candidate 2nd/3rd tap of a multi-click.
    private func followsTap(_ now: Double, _ cur: CGPoint) -> Bool {
        guard features.multiTap, let last = lastTapPos else { return false }
        return now - lastTapUpTime < features.doubleTapGap && distance(cur, last) < DOUBLE_TAP_MAX_SHIFT
    }

    private func touchEnded(_ now: Double, palm: Bool) {
        let cur = env.cursor()
        let duration = now - touchStartTime
        // A key pressed while the hand was on the pad: typing too.
        if features.typingGuard > 0 && env.secondsSinceKeypress() < duration { typing = true }
        let cursorMove = touchStartPos.map { distance(cur, $0) } ?? 0
        let travelLimit = followsTap(now, cur) ? DOUBLE_TAP_MAX_FINGER_TRAVEL : TAP_MAX_FINGER_TRAVEL

        if let start = dragStartPos, distance(cur, start) > DRAG_START_MOVE { waitingTapPos = nil }  // a drag too short to begin
        if !isDragging { releaseHeldTap() }  // a second tap or anything else: not a drag
        if isDragging && env.keepDragKeyDown() {
            carriedSince = env.monotonic()
            log.debug("drag kept going by its key")
            checkCarried()
        } else if isDragging {
            // The whole point: release the instant the last finger lifts.
            env.post(.leftMouseUp, cur, .left, 1, nil)
            isDragging = false
            dragFrameMono = 0
            forgetTaps()
            recordGesture(.drag)
            log.debug("drag ended")
        } else if palm {
            log.debug("touch ignored: palm")  // between two taps too: they stay a double-click
        } else if physicalClick || typing {
            forgetTaps()
            if typing { log.debug("touch ignored: typing") }
        } else if features.tapToClick
            && maxFingers == 1
            && duration < TAP_MAX_DURATION
            && cursorMove < TAP_MAX_CURSOR_MOVE
            && maxTravel < travelLimit
            && (now - lastMultitouchTime) > MULTITOUCH_COOLDOWN {
            let pos: CGPoint
            if followsTap(now, cur), let last = lastTapPos {
                clickCount += 1  // double, triple, ... at the same spot
                pos = last
            } else {
                clickCount = 1
                pos = cur
            }
            let hold = clickCount == 1 && features.tapDrag ? (selectedUnderTouch ? HELD_ARM_WINDOW : env.holdTapAt(pos)) : 0
            heldWindow = max(hold, features.dragWindow)
            if features.tapDrag, clickCount <= 2, let c = lastClick, distance(pos, c.pos) < DOUBLE_TAP_MAX_SHIFT,
               env.monotonic() - c.end < MIN_DOUBLE_CLICK_TIME, env.onDesktop(pos) {
                waitingTapPos = pos
            } else {
                env.post(.leftMouseDown, pos, .left, Int64(clickCount), nil)
                if hold > 0 {
                    // A selection tool acts on the click at once, and a button-up on one
                    // selected item drops the rest of the selection: hold it in case a drag follows.
                    heldTapPos = pos
                    log.debug("tap held: selection, selection tool, Desktop or Mission Control under the cursor")
                } else {
                    env.post(.leftMouseUp, pos, .left, Int64(clickCount), nil)
                    lastClick = (pos, env.monotonic())
                }
            }
            if heldTapPos != nil || waitingTapPos != nil {
                // Just after the window, so a touch at its edge still counts.
                env.after(heldWindow + 0.02) { [weak self] in
                    // Only for the latest tap: the first one's timer must not send the second early.
                    guard let self, self.lastTapUpTime == now, !(self.touching && self.dragStartPos != nil) else { return }
                    self.releaseHeldTap()
                }
            }
            lastTapUpTime = now
            lastTapPos = pos
            recordGesture(clickCount == 1 ? .click : clickCount == 2 ? .doubleClick : .tripleClick)
            log.debug("tap x\(self.clickCount) (\(Int(duration * 1000)) ms)")
        } else if features.rightClick
            && maxFingers == 2
            && duration < RIGHT_TAP_MAX_DURATION
            && maxCentroidTravel < RIGHT_TAP_MAX_CENTROID_TRAVEL {
            postControlClick(at: cur)
            lastMultitouchTime = now
            forgetTaps()
            recordGesture(.rightClick)
            // Kept in the log, so a menu nobody asked for can be explained: what were the two points?
            let points = tips.values.map {
                String(format: "%d at %.2f,%.2f size %.2f density %.2f, %d frames, %.0f ms ago",
                       $0.label, $0.start.x, $0.start.y, $0.size, $0.density, $0.frames, 1000 * (now - $0.since))
            }
            log.notice("right click at \(Int(cur.x)),\(Int(cur.y)): finger \(points.joined(separator: "; finger "), privacy: .public)")
        } else {
            if maxFingers > 1 { lastMultitouchTime = now }
            forgetTaps()
        }
        resetTouch()
    }
}
