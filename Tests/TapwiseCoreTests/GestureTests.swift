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
    var desktop = false { didSet { overlay = desktop } }
    var timerDelay = 0.0  // of the last timer set
    /// Goes up when an app starts dragging something out.
    var carried = 0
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
        env.onDesktop = { [unowned self] _ in desktop }
        env.keepDragKeyDown = { [unowned self] in dragKey }
        env.monotonic = { [unowned self] in T }
        env.askSelected = { [unowned self] _, done in
            if pending != nil { pending!.append(done) } else { done(selected) }
        }
        env.after = { [unowned self] s, fn in
            if s == POINTER_SETTLE_SECONDS { fn(); return }  // here the pointer moves before the frame comes
            timerDelay = s; timers.append(fn)
        }
        env.dragClipboard = { [unowned self] in carried }
        env.post = { [unowned self] type, _, _, clickState, _ in
            let names: [CGEventType: String] = [.leftMouseDown: "Ldown", .leftMouseUp: "Lup",
                                                .rightMouseDown: "Rdown", .rightMouseUp: "Rup"]
            if type == .leftMouseDragged {
                if ev.last != "drag" { ev.append("drag") }
            } else {
                ev.append("\(names[type]!)\(clickState)")
            }
        }
        env.postWithFlags = { [unowned self] type, p, b, c, d, flags in
            if flags.contains(.maskControl) {
                let names: [CGEventType: String] = [.leftMouseDown: "Cdown", .leftMouseUp: "Cup"]
                if let name = names[type] { self.ev.append("\(name)\(c)"); return }
            }
            env.post(type, p, b, c, d)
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
        var arr = (0..<n).map { fingertip(Int32($0), size: size, density: density) }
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
            feed(g, contacts.map { fingertip($0.0, $0.1, $0.2) })
            T += 0.008
        }
    }

    func gap(_ s: Double) { T += s }
}

func fingertip(_ id: Int32 = 0, _ x: Float = 0.5, _ y: Float = 0.5, size: Float = 0.8, density: Float = 1.25,
               label: Int32 = 0, state: Int32 = 0) -> MTFinger {
    var f = MTFinger()
    f.identifier = id; f.normalized.position = MTPoint(x: x, y: y)
    f.size = size; f.density = density; f.fingerId = label; f.state = state
    return f
}

let TAP = ["Ldown1", "Lup1"]
let DOUBLE = TAP + ["Ldown2", "Lup2"]
let DRAG = ["Ldown1", "drag", "Lup1"]
let RIGHT = ["Cdown1", "Cup1"]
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
        /// A thumb lying flat on the pad, as recorded: 2 frames like a finger, then macOS calls it a palm (7, or 12 beside a finger).
        private func thumb(_ frame: Int) -> MTFinger {
            fingertip(9, 0.16, 0.9, size: frame == 0 ? 0.7 : 1.3, label: frame < 2 ? 1 : 7, state: frame == 0 ? 3 : 4)
        }
        /// 23 of 23 taps were lost beside a resting thumb: it counted as a second finger.
        @Test func aRestingThumbLosesNoTaps() {
            #expect(run { f, g in
                for i in 0..<150 {  // three taps, 0.4 s apart
                    f.feed(g, [thumb(i)] + ((40..<48).contains(i % 50) ? [fingertip(1, label: 2, state: 4)] : [])); f.T += 0.008
                }
                f.feed(g, [])
            } == TAP + TAP + TAP)
        }
        /// One finger taps, the thumb or the faint side of the hand comes down with it: a click, no right-click menu.
        @Test func aTapWithTheHandOnThePadIsNoRightClick() {
            let edge = fingertip(8, 0.99, 0.08, size: 0.25, density: 0.21, label: 7, state: 2)
            for flatThumb in [true, false] {
                #expect(run { f, g in
                    for i in 0..<10 { f.feed(g, [flatThumb ? thumb(i) : edge, fingertip(1, label: 2, state: 4)]); f.T += 0.008 }
                    f.feed(g, [])
                } == TAP)
            }
        }
        /// Two real fingers beside it still right-click.
        @Test func rightClickBesideARestingThumb() {
            #expect(run { f, g in
                for i in 0..<60 { f.feed(g, [thumb(i)] + ((40..<50).contains(i) ? [fingertip(1), fingertip(2, 0.6)] : [])); f.T += 0.008 }
            } == RIGHT)
        }
        /// Three fingers brushed the pad, the middle one just above it: no right-click (recorded).
        @Test func aThirdFingerAboveThePadIsNoRightClick() {
            #expect(run { f, g in
                for _ in 0..<12 {
                    f.feed(g, [fingertip(1, 0.44, 0.32, density: 0.6, label: 2, state: 4), fingertip(2, 0.67, 0.71, density: 0.6, label: 4, state: 4),
                               fingertip(3, 0.5, 0.62, size: 0.16, density: 0.2, label: 3, state: 2)]); f.T += 0.008
                }
                f.feed(g, [])
            } == [])
        }
        @Test func aThumbAloneNeverClicks() {
            #expect(run { f, g in for i in 0..<12 { f.feed(g, [thumb(i)]); f.T += 0.008 }; f.feed(g, []) } == [])
        }
        /// It lands during a tap-drag and stays: the drag goes on, and ends when its own finger lifts. A finger that drags
        /// may press itself as flat as a thumb.
        @Test func aThumbLandingDuringADragChangesNothing() {
            let f = Fake(), g = f.install()
            f.frames(g, 1, 0.08); f.gap(0.1)
            for i in 0..<100 {
                f.cur.x += 3
                f.feed(g, [fingertip(1, size: i > 50 ? 1.8 : 0.8, label: 2)] + (i > 60 ? [thumb(i - 61)] : [])); f.T += 0.008
            }
            #expect(f.ev == TAP + ["Ldown1", "drag"])
            f.feed(g, [thumb(40)])
            #expect(f.ev == TAP + DRAG)
        }
        /// Each time the thumb landed, its first frames counted as a second finger. They added up and dropped the file.
        @Test func aThumbLandingAgainAndAgainKeepsTheDrag() {
            let f = Fake(), g = f.install()
            f.frames(g, 1, 0.08); f.gap(0.1)
            for i in 0..<160 {
                f.cur.x += 3
                f.feed(g, [fingertip(1, label: 2)] + (i >= 60 && i % 30 < 12 ? [thumb(i % 30)] : [])); f.T += 0.008
            }
            #expect(g.isDragging)
            f.feed(g, [])
        }
        /// A finger hovers just above the pad while another taps. `hover` and `tap`: their frames.
        private func tapBeside(_ g: Gestures, _ f: Fake, density: Float, hover: Range<Int>, tap: Range<Int>) {
            for i in 0..<max(hover.upperBound, tap.upperBound) {
                f.feed(g, (tap.contains(i) ? [fingertip(1, 0.45, 0.6, size: 0.6, label: 2, state: 4)] : [])
                    + (hover.contains(i) ? [fingertip(2, 0.73, 0.26, size: 0.16, density: density, label: 1, state: 2)] : [])); f.T += 0.008
            }
            f.feed(g, [])
        }
        /// The first two as recorded: one opened the right-click menu, the other was lost.
        @Test func aHoveringFingerIsNoSecondFinger() {
            #expect(run { f, g in tapBeside(g, f, density: 0.30, hover: 0..<7, tap: 0..<10) } == TAP)
            #expect(run { f, g in tapBeside(g, f, density: 0.12, hover: 0..<14, tap: 8..<19) } == TAP)
            #expect(run { f, g in f.frames(g, 1, 0.08); f.gap(0.1); tapBeside(g, f, density: 0.30, hover: 0..<7, tap: 0..<10) } == DOUBLE)
            #expect(run { f, g in f.frames(g, 1, 0.08, size: 0.16, density: 0.45) } == [], "alone it never clicks")
        }
        /// The lightest real two-finger tap measured, weaker still in its first frame.
        @Test func aLightTwoFingerTapStillRightClicks() {
            #expect(run { f, g in
                for i in 0..<10 {
                    let up: Float = i == 0 ? 0.4 : 1
                    f.feed(g, [fingertip(1, 0.38, 0.59, size: 0.58, density: 1.32 * up, label: 2), fingertip(2, 0.48, 0.91, size: 0.34, density: 0.79 * up, label: 3)]); f.T += 0.008
                }
                f.feed(g, [])
            } == RIGHT)
        }
        /// At the pad's top edge macOS calls a finger a palm for its first 3-6 frames. A thumb that rested there is no tap either way.
        @Test func aFingerAtTheTopEdgeTaps() {
            func touch(_ asPalm: Int) -> [String] {
                run { f, g in
                    for i in 0..<(asPalm + 8) { f.feed(g, [fingertip(1, 0.6, 1, label: i < asPalm ? 12 : 2, state: 4)]); f.T += 0.008 }
                    f.feed(g, [])
                }
            }
            #expect(touch(6) == TAP)
            #expect(touch(60) == [])
        }
        @Test func aKeyPressedDuringATouchIsTyping() {
            #expect(run { f, g in f.raw(g, [ONE, ONE, ONE]); f.key = 0.01; f.raw(g, [ONE, ONE, []]) } == [])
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
        /// macOS moves the pointer a moment after the trackpad frame reaches us. Our own move, read before that and
        /// landing after it, put the pointer back, frame after frame: it stuck, then jumped by up to 226 px.
        @Test func aDragNeverThrowsThePointerBack() {
            let f = Fake(), g = f.install()
            var sent: CGPoint?, moves = 0
            env.post = { type, p, _, _, _ in if type == .leftMouseDragged { sent = p; moves += 1 } }
            env.after = { _, fn in f.timers.append(fn) }
            f.frames(g, 1, 0.08); f.gap(0.1)
            for step in 0..<50 {
                sent = nil
                f.feed(g, [fingertip()])  // the frame reaches us,
                let place = CGPoint(x: 100 + 10 * step, y: 100)
                f.cur = place  // then macOS moves the pointer,
                if let p = sent { f.cur = p }  // then what we sent at once lands
                f.fireTimers()
                if let p = sent { f.cur = p }
                #expect(f.cur == place, "step \(step)")
                f.T += 0.008
            }
            #expect(moves > 40, "the drag went on")
        }
        /// Over another app macOS handles about 120 moves a second of a file it carries, and its own fill that. Ours came on
        /// top (125 more, also with the finger still): the file trailed up to 1 s behind and landed late.
        @Test func aCarriedFileGetsFewMoves() {
            let f = Fake(), g = f.install()
            var moves = 0
            env.post = { type, _, _, _, _ in if type == .leftMouseDragged { moves += 1 } }
            f.frames(g, 1, 0.08); f.gap(0.1)
            /// So many trackpad frames, 125 a second.
            func frames(_ n: Int, moving: Bool = true) -> Int {
                moves = 0
                for _ in 0..<n { if moving { f.cur.x += 2 }; f.feed(g, [fingertip()]); f.T += 0.008 }
                return moves
            }
            #expect(frames(125) > 100, "a window or a selection follows every step")
            #expect(frames(125, moving: false) == 0, "a still finger moves nothing")
            f.carried += 1  // the app has started to drag a file out
            #expect(frames(1) == 1, "the first goes out at once: it opens the shelf")
            #expect((3...4).contains(frames(125)))
        }

        @Test func dragInterruptedBySleepReleasesButton() {
            #expect(run { f, g in
                f.frames(g, 1, 0.08); f.gap(0.1)
                let arr = [fingertip()]
                for _ in 0..<14 { f.feed(g, arr); f.T += 0.01 }
                for _ in 0..<30 { f.cur.x += 3; f.feed(g, arr); f.T += 0.01 }
                g.reset()
            } == TAP + DRAG)
        }
        @Test func slowSecondTap150msIsDoubleClick() {
            #expect(run { f, g in f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.15) } == DOUBLE)
        }
        @Test func tapThenTouchAndHoldStillIsPress() {
            // Held down until the finger lifts; a still finger moves nothing.
            #expect(run { f, g in f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.4) } == TAP + TAP)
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
        /// On the Desktop, tap a file and tap-tap-drag it: the second tap waits, and the drag's press waits
        /// until half a second after the first click, or Finder lets go of the file.
        @Test(arguments: [0.2, 0.4]) func tapThenTapTapDragMovesTheFile(_ between: Double) {
            let second = between < 0.3 ? ["Ldown2", "Lup2"] : TAP
            var up = 0.0, down = 0.0
            let taps = { (f: Fake, g: Gestures) in
                let post = env.post
                env.post = { type, p, b, c, d in
                    if type == .leftMouseUp { up = f.T } else if type == .leftMouseDown { down = f.T }
                    post(type, p, b, c, d)
                }
                f.desktop = true
                f.frames(g, 1, 0.08); f.gap(between)
                if between > 0.3 { f.fireTimers() }
                f.frames(g, 1, 0.08); f.gap(0.1)
                up = g.lastClick!.end
            }
            let clicked = { (f: Fake, g: Gestures) in taps(f, g); f.fireTimers() }
            #expect(run(clicked) == TAP + second, "no third touch: ordinary taps")
            var firstUp = 0.0
            #expect(run { f, g in
                taps(f, g); firstUp = up
                f.frames(g, 1, 0.8, move: (80, 0), travel: 0.2); f.fireTimers()
            } == TAP + DRAG)
            #expect(down - firstUp >= MIN_DOUBLE_CLICK_TIME && down - firstUp < MIN_DOUBLE_CLICK_TIME + 0.05)
            #expect(run { f, g in taps(f, g); f.frames(g, 1, 0.1, move: (80, 0), travel: 0.2); f.fireTimers() } == TAP, "too short: nothing, and the file stays closed")
            #expect(run { f, g in taps(f, g); f.btn = true; f.frames(g, 1, 0.4, move: (80, 0), travel: 0.2); f.fireTimers() } == TAP, "a real press is macOS's")
        }
        @Test func theFirstTapsTimerDoesNotOpenTheFileEarly() {
            #expect(run { f, g in
                f.desktop = true
                f.frames(g, 1, 0.08); f.gap(0.1); f.frames(g, 1, 0.08); f.timers[0]()
            } == TAP)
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
            let spaces = (layer: 14, owner: "WindowManager", bounds: CGRect(x: 0, y: 0, width: 1512, height: 128))
            #expect(isWindowOverview([dock, overview, spaces, edge, desktop, backstop], at: p, screens: [full]), "the Desktop can stay in the list")
            let older = (layer: 18, owner: "程序坞", bounds: full)  // before macOS 27, here in Chinese
            #expect(isWindowOverview([dock, older, edge, desktop], at: p, screens: [full]))
            #expect(!isWindowOverview([dock, edge, desktop], at: p, screens: [full]), "the Dock on its own")
        }
        @Test func fingerRecordLayoutMatchesMultitouchSupport() {
            #expect(MemoryLayout<MTFinger>.stride == 96)
            #expect(MemoryLayout<MTFinger>.offset(of: \.identifier) == 16)
            #expect(MemoryLayout<MTFinger>.offset(of: \.normalized) == 32)
        }
    }
}
