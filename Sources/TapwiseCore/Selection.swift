import ApplicationServices
import Foundation

// Is what's under the finger already selected? A tap there must hold its press:
// on the button-up many views (the Desktop, Mail and Notes lists, text views)
// keep only the item under the cursor, so a tap-tap-drag would move one file
// or start a new text selection instead of moving the selection.

private let selectionQueue = DispatchQueue(label: "touchsnap.selection", qos: .userInteractive)
let axSystemWide: AXUIElement = {
    let e = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(e, 0.1)  // a frozen app under the finger answers in 0.1 s, not 6
    return e
}()
private var asking = false  // guarded by stateLock: one question at a time

/// Called on the state lock; `done` runs later on the state lock.
func askSelectedAt(_ p: CGPoint, _ done: @escaping (Bool) -> Void) {
    if asking { return }  // a slow app is still answering the last one: no hold
    asking = true
    selectionQueue.async {
        let sel = askAbout(p, fallback: false) { isSelected(at: p) }
        stateLock.lock(); defer { stateLock.unlock() }
        asking = false
        done(sel)
    }
}

/// Runs `ask`, which asks macOS what is at `p`. Over one of our own windows macOS answers on the
/// calling thread, and SwiftUI stops the app unless that is the main one: ask there, and use
/// `fallback` if it is busy.
func askAbout<T>(_ p: CGPoint, fallback: T, ourWindow: (CGPoint) -> Bool = ourWindowIsAt, _ ask: @escaping () -> T) -> T {
    guard !Thread.isMainThread, ourWindow(p) else { return ask() }
    let answered = DispatchSemaphore(value: 0)
    var answer = fallback, late = false
    let lock = NSLock()
    DispatchQueue.main.async {
        lock.lock(); let skip = late; lock.unlock()
        if skip { return }
        let a = ask()
        lock.lock(); answer = a; lock.unlock()
        answered.signal()
    }
    _ = answered.wait(timeout: .now() + 0.1)
    lock.lock(); defer { lock.unlock() }
    late = true
    return answer
}

/// Also true for a window of ours behind others: asking on the main thread is right for those too.
private func ourWindowIsAt(_ p: CGPoint) -> Bool {
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    return list.contains { w in
        guard w[kCGWindowOwnerPID as String] as? Int32 == getpid(), let d = w[kCGWindowBounds as String] as? NSDictionary,
              let b = CGRect(dictionaryRepresentation: d) else { return false }
        return b.contains(p)
    }
}

func axValue(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
}

private func isSelected(at p: CGPoint) -> Bool {
    var hit: AXUIElement?
    guard AXUIElementCopyElementAtPosition(axSystemWide, Float(p.x), Float(p.y), &hit) == .success,
          var el = hit else { return false }
    AXUIElementSetMessagingTimeout(el, 0.1)
    // Selected text, and the finger is on it.
    if let r = axValue(el, kAXSelectedTextRangeAttribute), CFGetTypeID(r) == AXValueGetTypeID() {
        var range = CFRange()
        if AXValueGetValue(r as! AXValue, .cfRange, &range), range.length > 0 {
            var b: CFTypeRef?, rect = CGRect.zero
            if AXUIElementCopyParameterizedAttributeValue(el, kAXBoundsForRangeParameterizedAttribute as CFString, r, &b) == .success,
               let b, CFGetTypeID(b) == AXValueGetTypeID(), AXValueGetValue(b as! AXValue, .cgRect, &rect) {
                return rect.contains(p)
            }
        }
    }
    // A selected file, row or cell, or a part of one (its name, its icon).
    for _ in 0..<4 {
        if (axValue(el, kAXSelectedAttribute) as? Bool) == true { return true }
        guard let parent = axValue(el, kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID() else { return false }
        el = parent as! AXUIElement
        AXUIElementSetMessagingTimeout(el, 0.1)
    }
    return false
}
