// Gesture tests: fake fingers, fake clock,
// fake cursor. Nothing is posted to the system.
import CoreGraphics
import Testing
@testable import TapwiseCore

/// All suites touch the engine's globals (env, features), so they run one at a time.
@Suite(.serialized) struct Engine_ {}

final class Fake {
    var T = 1000.0
    var cur = CGPoint(x: 100, y: 100)
    var btn = false
    var key = 99.0
    var ev: [String] = []
    var overlay = false
    var holdTime = HELD_ARM_WINDOW
    var timerDelay = 0.0  // of the last timer set
    /// The keep-dragging key is held.
    var dragKey = false
    /// What macOS says is under the finger: something already selected.
    var selected = false
    /// When set, answers wait here instead of arriving at once (a slow app).
    var pending: [(Bool) -> Void]?
    var timers: [() -> Void] = []
    /// Runs the timers the engine set (the held release of a tap).
    func fireTimers() { let t = timers; timers = []; t.forEach { $0() } }

    /// Installs fakes into the engine and returns a fresh Gestures.
    func install() -> Gestures {
        features = Features()
        env = Env()
        env.cursor = { [unowned self] in cur }
        env.physicalButtonDown = { [unowned self] in btn }
        env.secondsSinceKeypress = { [unowned self] in key }
        env.holdTapAt = { [unowned self] _ in overlay ? holdTime : 0 }
        env.keepDragKeyDown = { [unowned self] in dragKey }
        env.monotonic = { [unowned self] in T }
        env.askSelected = { [unowned self] _, done in
            if pending != nil { pending!.append(done) } else { done(selected) }
        }
        env.after = { [unowned self] s, fn in timerDelay = s; timers.append(fn) }
        env.post = { [unowned self] type, _, _, clickState, _ in
            let names: [CGEventType: String] = [.leftMouseDown: "Ldown", .leftMouseUp: "Lup",
                                                .rightMouseDown: "Rdown", .rightMouseUp: "Rup"]
            if type == .leftMouseDragged {
                if ev.last != "drag" { ev.append("drag") }
            } else {
                ev.append("\(names[type]!)\(clickState)")
            }
        }
        return Gestures()
    }

    func feed(_ g: Gestures, _ fingers: [MTFinger], _ now: Double? = nil) {
        fingers.withUnsafeBufferPointer { g.onFrame($0, now: now ?? T) }
    }

    /// One touch of `n` fingers lasting `dur` s. `hold` = still phase before any
    /// movement; `move` = cursor px, `travel` = finger travel on the glass
    /// (fraction of pad), both spread over `dur`. `now` = hardware clock.
    func frames(_ g: Gestures, _ n: Int, _ dur: Double, move: (Double, Double) = (0, 0), travel: Double = 0,
                hold: Double = 0, size: Float = 0.8, density: Float = 1.25, now: (() -> Double)? = nil) {
        var arr = (0..<n).map { i -> MTFinger in
            var f = MTFinger()
            f.identifier = Int32(i)
            f.size = size
            f.density = density
            f.normalized.position = MTPoint(x: 0.5, y: 0.5)
            return f
        }
        let holdEnd = T + hold
        while T < holdEnd {
            feed(g, arr, now?())
            T += 0.01
        }
        let steps = max(Int(dur / 0.01), 1)
        for s in 0...steps {
            for i in 0..<n { arr[i].normalized.position.x = Float(0.5 + travel * Double(s) / Double(steps)) }
            if s > 0 { cur = CGPoint(x: cur.x + move.0 / Double(steps), y: cur.y + move.1 / Double(steps)) }
            feed(g, arr, now?())
            T += 0.01
        }
        feed(g, [], now?())
    }

    /// Explicit frames: each entry lists (id, x, y) contacts, 8 ms apart.
    func raw(_ g: Gestures, _ seq: [[(Int32, Float, Float)]]) {
        for contacts in seq {
            feed(g, contacts.map {
                var f = MTFinger(); f.identifier = $0.0; f.normalized.position = MTPoint(x: $0.1, y: $0.2)
                f.size = 0.8; f.density = 1.25  // a fingertip
                return f
            })
            T += 0.008
        }
    }

    func gap(_ s: Double) { T += s }
}

let TAP = ["Ldown1", "Lup1"]
let DOUBLE = TAP + ["Ldown2", "Lup2"]
let DRAG = ["Ldown1", "drag", "Lup1"]
let RIGHT = ["Rdown1", "Rup1"]
let ONE: [(Int32, Float, Float)] = [(0, 0.5, 0.5)]
let PHANTOM: [(Int32, Float, Float)] = [(0, 0.5, 0.5), (9, 0.52, 0.5)]
let TWO: [(Int32, Float, Float)] = [(0, 0.4, 0.5), (1, 0.6, 0.5)]
let TWO_SWAPPED: [(Int32, Float, Float)] = [(1, 0.4, 0.5), (0, 0.6, 0.5)]

/// Runs one scenario on a fresh engine and returns the posted events.
func run(_ body: (Fake, Gestures) -> Void) -> [String] {
    let f = Fake()
    let g = f.install()
    body(f, g)
    return f.ev
}

extension Engine_ {
    @Suite struct GestureTests {
        @Test func singleTap() { #expect(run { f, g in f.frames(g, 1, 0.08) } == TAP) }
        @Test func doubleTap() {
            #expect(run { f, g in f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.08) } == DOUBLE)
        }
        @Test func tripleTap() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.08)
            } == DOUBLE + ["Ldown3", "Lup3"])
        }
        @Test func tapRestThenDrag() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16)
            } == TAP + DRAG)
        }
        @Test func slowTapsAreTwoSingles() {
            #expect(run { f, g in f.frames(g, 1, 0.08); f.gap(0.6); f.frames(g, 1, 0.08) } == TAP + TAP)
        }
        @Test func cursorMoveIsNothing() { #expect(run { f, g in f.frames(g, 1, 0.3, move: (200, 0), travel: 0.3) } == []) }
        @Test func twoFingerTapIsRightClick() { #expect(run { f, g in f.frames(g, 2, 0.08) } == RIGHT) }
        @Test func twoFingerScrollIsNothing() { #expect(run { f, g in f.frames(g, 2, 0.4, travel: 0.2) } == []) }
        @Test func tapRightAfterScrollIgnored() {
            #expect(run { f, g in f.frames(g, 2, 0.4, travel: 0.2); f.gap(0.1); f.frames(g, 1, 0.08) } == [])
        }
        /// The ripple needs each gesture once, where the pointer is; a scroll is none.
        @Test func gesturesAreReported() {
            var seen: [GestureKind] = [], at: CGPoint?
            onGesture = { seen.append($0); at = $1 }
            defer { onGesture = nil }
            _ = run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.08); f.gap(1)
                f.frames(g, 2, 0.4, travel: 0.2); f.gap(1); f.frames(g, 2, 0.08)
            }
            #expect(seen == [.click, .doubleClick, .rightClick] && at == CGPoint(x: 100, y: 100))
            #expect(!Features().tapRipple, "off until the user asks for it")
        }
        @Test func physicalClickNotDoubled() { #expect(run { f, g in f.btn = true; f.frames(g, 1, 0.1) } == []) }
        // Sizes recorded on a MacBook trackpad: fingertip taps size 0.5-1.3 and
        // density 1.15-1.5; a palm size 1.6-10.5 (density ~2); a palm's faint edge
        // density 0.05-0.12. Each of the last two once clicked by mistake.
        @Test func palmNeverClicks() { #expect(run { f, g in f.frames(g, 1, 0.12, size: 6.8, density: 2.0) } == []) }
        @Test func faintPalmEdgeNeverClicks() { #expect(run { f, g in f.frames(g, 1, 0.05, size: 0.1, density: 0.12) } == []) }
        @Test func palmNeverRightClicks() { #expect(run { f, g in f.frames(g, 2, 0.12, size: 6.8, density: 2.0) } == []) }
        @Test func smallAndBigFingertipsStillClick() {
            #expect(run { f, g in f.frames(g, 1, 0.04, size: 0.52, density: 1.15) } == TAP)
            #expect(run { f, g in f.frames(g, 1, 0.06, size: 1.3, density: 1.5) } == TAP)
        }
        // A quick new tap-tap-drag right after a drop (0.1 s, measured) must work.
        @Test func newTapDragRightAfterDrop() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16)
                f.gap(0.1); f.frames(g, 1, 0.06); f.gap(0.1); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16)
            } == TAP + DRAG + TAP + DRAG)
        }
        @Test func palmTapWhileTypingIgnored() { #expect(run { f, g in f.key = 0.1; f.frames(g, 1, 0.08) } == []) }
        @Test func tapThenMoveCursorAfter200msIsNoDrag() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.20); f.frames(g, 1, 0.4, move: (150, 40), travel: 0.3)
            } == TAP)
        }
        @Test func tapThenMoveAfter170msMeasuredMinIsNoDrag() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.17); f.frames(g, 1, 0.4, move: (150, 40), travel: 0.3)
            } == TAP)
        }
        @Test func doubleTapDrag110msGapMeasuredMax() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.11); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2)
            } == TAP + DRAG)
        }
        @Test func doubleTapDragSlidesAfter70ms() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.12); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.07)
            } == TAP + DRAG)
        }
        @Test func doubleTapDragSlowSlideRightAway() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.12); f.frames(g, 1, 0.8, move: (40, 0), travel: 0.08)
            } == TAP + DRAG)
        }
        @Test func doubleTapDragSlidingAsItLands() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.3, move: (60, 0), travel: 0.1)
            } == TAP + DRAG)
        }
        @Test func noDragAfterDoubleClick() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.08); f.gap(0.1)
                f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2)
            } == DOUBLE)
        }
        @Test func dragInterruptedBySleepReleasesButton() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.1)
                let arr = [MTFinger()]
                for _ in 0..<14 { f.feed(g, arr); f.T += 0.01 }
                for _ in 0..<30 { f.cur.x += 3; f.feed(g, arr); f.T += 0.01 }
                g.reset()
            } == TAP + DRAG)
        }
        @Test func slowSecondTap150msIsDoubleClick() {
            #expect(run { f, g in f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.15) } == DOUBLE)
        }
        @Test func tapThenTouchAndHoldStillIsPress() {
            #expect(run { f, g in f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.4) } == TAP + DRAG)
        }
        @Test func hardwareTimestampsBeatStalledWallClock() {
            // Hardware timestamps say 80 ms; the wall clock is wildly off.
            #expect(run { f, g in
                var hw = 5000.0
                f.T += 123
                f.frames(g, 1, 0.08, now: { hw += 0.01; return hw })
            } == TAP)
        }
        @Test func phantomSecondContactIsStillATap() {
            #expect(run { f, g in f.raw(g, [PHANTOM] + Array(repeating: ONE, count: 8) + [[]]) } == TAP)
        }
        @Test func doubleTapWhereBothTapsHavePhantomContacts() {
            #expect(run { f, g in
                f.raw(g, [PHANTOM] + Array(repeating: ONE, count: 8) + [[]]); f.gap(0.1)
                f.raw(g, [PHANTOM, PHANTOM] + Array(repeating: ONE, count: 7) + [[]])
            } == DOUBLE)
        }
        @Test func sloppySecondTapIsDoubleClick() {
            #expect(run { f, g in f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.07, travel: 0.06) } == DOUBLE)
        }
        @Test func sloppyFirstTapIsTap() { #expect(run { f, g in f.frames(g, 1, 0.07, travel: 0.06) } == TAP) }
        @Test func firstTouchSliding10PercentIsNotATap() { #expect(run { f, g in f.frames(g, 1, 0.07, travel: 0.10) } == []) }
        @Test func slowTap280msIsClick() { #expect(run { f, g in f.frames(g, 1, 0.28) } == TAP) }
        @Test func secondTapWith5pxWobbleIsDoubleClickNotPress() {
            #expect(run { f, g in f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.07, move: (5, 0)) } == DOUBLE)
        }
        @Test func twoFingerTapLasting220msIsRightClick() {
            #expect(run { f, g in f.raw(g, Array(repeating: TWO, count: 27) + [[]]) } == RIGHT)
        }
        @Test func twoFingerTapWithFingerIDSwapIsRightClick() {
            #expect(run { f, g in
                f.raw(g, Array(repeating: TWO, count: 5) + Array(repeating: TWO_SWAPPED, count: 5) + [[]])
            } == RIGHT)
        }
        @Test func twoFingerFlickIsNothing() {
            #expect(run { f, g in
                let seq = (0...20).map { i -> [(Int32, Float, Float)] in
                    let d = Float(0.15 * Double(i) / 20)
                    return [(0, 0.4 + d, 0.5), (1, 0.6 + d, 0.5)]
                }
                f.raw(g, seq + [[]])
            } == [])
        }
        @Test func phantomContactDuringDragDoesNotEndIt() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.1)
                f.raw(g, Array(repeating: ONE, count: 14))
                for i in 0..<30 {
                    f.cur.x += 3
                    f.raw(g, [i == 10 ? PHANTOM : ONE])
                }
                f.raw(g, [[]])
            } == TAP + DRAG)
        }

        // Menu toggles.
        @Test func tapToClickOffPostsNothing() {
            #expect(run { f, g in features.tapToClick = false; f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.4) } == [])
        }
        @Test func multiTapOffGivesSingles() {
            #expect(run { f, g in features.multiTap = false; f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.08) } == TAP + TAP)
        }
        @Test func tapDragOffNeverDrags() {
            #expect(run { f, g in
                features.tapDrag = false
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2)
            } == TAP)
        }
        @Test func rightClickOffPostsNothing() {
            #expect(run { f, g in features.rightClick = false; f.frames(g, 2, 0.08) } == [])
        }
        // A screen-selection tool (screenshot, recording, Claude's selector)
        // acts on a click at once, so there a tap holds the button until it's
        // clear no drag follows: tap-tap-drag then reaches it as one press.
        @Test func selectionToolTapReleasesAfterTheArmWindow() {
            #expect(run { f, g in f.overlay = true; f.frames(g, 1, 0.08) } == ["Ldown1"])
            #expect(run { f, g in f.overlay = true; f.frames(g, 1, 0.08); f.gap(0.2); f.fireTimers() } == TAP)
        }
        @Test func selectionToolTapDragIsOnePress() {
            #expect(run { f, g in
                f.overlay = true
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16)
                f.fireTimers()
            } == DRAG)
        }
        // A tap on something already selected (Desktop icons, list rows, selected
        // text): its button-up would drop the rest of the selection, so it holds too.
        @Test func tapOnSelectionHoldsAndTapDragMovesIt() {
            #expect(run { f, g in f.selected = true; f.frames(g, 1, 0.08) } == ["Ldown1"])
            #expect(run { f, g in f.selected = true; f.frames(g, 1, 0.08); f.gap(0.2); f.fireTimers() } == TAP)
            #expect(run { f, g in
                f.selected = true
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16)
                f.fireTimers()
            } == DRAG)
        }
        @Test func lateSelectionAnswerNeverDelaysATap() {
            #expect(run { f, g in
                f.pending = []
                f.frames(g, 1, 0.08)
                f.pending!.forEach { $0(true) }  // the answer comes after the lift
                f.gap(0.2); f.fireTimers()
            } == TAP)
            // ...nor the next tap: an answer belongs to the touch that asked.
            #expect(run { f, g in
                f.pending = []
                f.frames(g, 1, 0.08); f.gap(0.5)
                let first = f.pending![0]
                f.frames(g, 1, 0.08) { first(true); return f.T }
            } == TAP + TAP)
        }
        @Test func selectionToolHeldPressIsNotMistakenForAPhysicalOne() {
            // macOS reports our own held press as the button being down.
            #expect(run { f, g in
                f.overlay = true
                f.frames(g, 1, 0.08); f.btn = true; f.gap(0.1)
                f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16)
                f.fireTimers()
            } == DRAG)
        }
        @Test func selectionToolGivesTheFingerLongerToComeBack() {
            // 0.2 s is too late for a drag elsewhere (cursor moves land after 0.17 s),
            // but in a selection tool people take a moment before dragging.
            #expect(run { f, g in
                f.overlay = true
                f.frames(g, 1, 0.08); f.btn = true; f.gap(0.2)
                f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16)
                f.fireTimers()
            } == DRAG)
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.2); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16)
            } == TAP)
        }
        @Test func selectionToolDoubleTapStillDoubleClicks() {
            #expect(run { f, g in
                f.overlay = true
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.08); f.fireTimers()
            } == DOUBLE)
        }
        @Test func selectionToolScrollAfterTapReleases() {
            #expect(run { f, g in
                f.overlay = true
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 2, 0.4, travel: 0.2); f.fireTimers()
            } == TAP)
        }
        @Test func selectionToolTimerDuringSecondTouchWaits() {
            // The release timer fires while the finger is back down: keep holding.
            #expect(run { f, g in
                f.overlay = true
                f.frames(g, 1, 0.08); f.gap(0.1)
                let down = f.T
                f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16) {
                    if f.T > down + 0.05 { f.fireTimers() }  // finger already back down
                    return f.T
                }
            } == DRAG)
        }
        // Windows seen on a real Mac: only real selection tools may hold taps.
        @Test func onlyRealSelectionToolsCount() {
            let screen = [CGRect(x: 0, y: 0, width: 1512, height: 982)]
            let full = screen[0], p = CGPoint(x: 700, y: 500)
            #expect(isSelectionOverlay(layer: 1498, owner: "screencapture", bounds: full, at: p, screens: screen))
            #expect(isSelectionOverlay(layer: 1000, owner: "Claude", bounds: full, at: p, screens: screen))
            #expect(isSelectionOverlay(layer: 2147483628, owner: "Vorssaint", bounds: full, at: p, screens: screen))
            // Always there on some Macs: taps there must stay instant.
            #expect(!isSelectionOverlay(layer: 20, owner: "Dock", bounds: full, at: p, screens: screen))
            #expect(!isSelectionOverlay(layer: 19, owner: "WindowManager", bounds: full, at: p, screens: screen))
            #expect(!isSelectionOverlay(layer: 25, owner: "Sapphire", bounds: CGRect(x: 0, y: 0, width: 1512, height: 964), at: p, screens: screen))
            #expect(!isSelectionOverlay(layer: 0, owner: "Edge", bounds: full, at: p, screens: screen))
        }
        // Windows seen on a real Mac, front to back: taps on the Desktop hold too.
        @Test func desktopUnderTheCursorHoldsTaps() {
            let full = CGRect(x: 0, y: 0, width: 1512, height: 982)
            let desktop = (layer: -2147483603, owner: "Finder", bounds: full)
            let backstop = (layer: -2147483624, owner: "WindowManager", bounds: full)
            let sapphire = (layer: 25, owner: "Sapphire", bounds: CGRect(x: 0, y: 0, width: 1512, height: 964))
            let panel = (layer: 8, owner: "Vorssaint", bounds: CGRect(x: 316, y: 159, width: 880, height: 448))
            let finder = (layer: 0, owner: "Finder", bounds: CGRect(x: 266, y: 110, width: 980, height: 630))
            let p = CGPoint(x: 100, y: 900), inFinder = CGPoint(x: 700, y: 500)
            #expect(isDesktop([sapphire, desktop, backstop], at: p))
            #expect(isDesktop([panel, sapphire, finder, desktop], at: p))
            // A Finder window or any app window in front keeps taps instant.
            #expect(!isDesktop([sapphire, finder, desktop], at: inFinder))
            #expect(!isDesktop([(layer: 0, owner: "Code", bounds: full), desktop], at: p))
            #expect(!isDesktop([backstop], at: p))
        }
        // Mission Control: a tap opens a window, so it waits only the usual drag rhythm.
        @Test func missionControlTapWaitsLess() {
            var delay = 0.0
            #expect(run { f, g in
                f.overlay = true; f.holdTime = DRAG_ARM_WINDOW
                f.frames(g, 1, 0.08); delay = f.timerDelay
                f.gap(0.1); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16); f.fireTimers()
            } == DRAG)
            #expect(delay > DRAG_ARM_WINDOW && delay < 0.17)
            #expect(run { f, g in
                f.overlay = true; f.holdTime = DRAG_ARM_WINDOW
                f.frames(g, 1, 0.08); f.gap(0.2); f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2, hold: 0.16); f.fireTimers()
            } == TAP, "too late to drag, as everywhere else")
        }
        // Windows seen on macOS 27.4 with Mission Control open.
        @Test func missionControlHoldsTaps() {
            let full = CGRect(x: 0, y: 0, width: 1512, height: 982), p = CGPoint(x: 400, y: 400)
            let dock = (layer: 20, owner: "Dock", bounds: full)
            let overview = (layer: 19, owner: "WindowManager", bounds: full)
            let edge = (layer: 0, owner: "Microsoft Edge", bounds: CGRect(x: 366, y: 232, width: 1138, height: 714))
            let desktop = (layer: -2147483603, owner: "Finder", bounds: full)
            let backstop = (layer: -2147483624, owner: "WindowManager", bounds: full)
            #expect(isWindowOverview([dock, overview, edge, backstop], at: p, screens: [full]))
            #expect(!isWindowOverview([dock, overview, edge, desktop, backstop], at: p, screens: [full]), "a Mac that always shows it: taps stay instant")
            #expect(!isWindowOverview([dock, edge, backstop], at: p, screens: [full]), "a full-screen app: no Desktop, but no overview")
            #expect(!isWindowOverview([overview, edge], at: CGPoint(x: 2000, y: 400), screens: [full]), "another display")
        }
        @Test func fingerRecordLayoutMatchesMultitouchSupport() {
            #expect(MemoryLayout<MTFinger>.stride == 96)
            #expect(MemoryLayout<MTFinger>.offset(of: \.identifier) == 16)
            #expect(MemoryLayout<MTFinger>.offset(of: \.normalized) == 32)
        }
    }
}
