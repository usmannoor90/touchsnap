// Prints what TouchSnap asks before it changes a key in Finder: how fast Finder answers, what has the keyboard, and the key watchers.
// Only reads. Used by try-app-on-github.sh when Return did the wrong thing.
import AppKit

func ask(_ el: AXUIElement, _ name: String) -> (CFTypeRef?, String) {
    var value: CFTypeRef?
    let start = Date(), err = AXUIElementCopyAttributeValue(el, name as CFString, &value)
    return (value, "\(name) error \(err.rawValue) in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
}

let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")[0].processIdentifier
let app = AXUIElementCreateApplication(finder)
print("permission \(AXIsProcessTrusted()), in front \(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nothing")")
for limit in [0.1, 0.1, 0.1, 3] as [Float] {  // TouchSnap waits 0.1 s
    AXUIElementSetMessagingTimeout(app, limit)
    let front = ask(app, "AXFrontmost"), focus = ask(app, "AXFocusedUIElement")
    var role = "-"
    if let el = focus.0 { role = "\(ask(el as! AXUIElement, "AXRole").0 ?? "-" as CFString) / \(ask(el as! AXUIElement, "AXSubrole").0 ?? "-" as CFString)" }
    print("limit \(limit) s: \(front.1) = \(front.0.map { "\($0)" } ?? "-"); \(focus.1) = \(role)")
}
var taps = [CGEventTapInformation](repeating: .init(), count: 32), count: UInt32 = 0
CGGetEventTapList(32, &taps, &count)
for t in taps.prefix(Int(count)) {
    print("watcher of \(NSRunningApplication(processIdentifier: t.tappingProcess)?.localizedName ?? "pid \(t.tappingProcess)"): on \(t.enabled), events \(String(t.eventsOfInterest, radix: 16)), slowest \(t.maxUsecLatency) µs")
}
for w in CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? [] {
    print("window \(w[kCGWindowOwnerName as String] ?? "?"), layer \(w[kCGWindowLayer as String] ?? "?"), height \((w[kCGWindowBounds as String] as? [String: Any])?["Height"] ?? "?")")
}
