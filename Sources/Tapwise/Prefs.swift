import AppKit
import ApplicationServices
import ServiceManagement
import TapwiseCore

let repoURL = "https://github.com/usmannoor90/touchsnap"

/// One user-facing switch, shared by the menu and the window.
struct Toggle_ {
    let key: String, title: String
    let short: String  // on the menu's tiles
    let detail: String, symbol: String
    let path: WritableKeyPath<Features, Bool>
}

enum Prefs {
    static let gestures = [
        Toggle_(key: "tapToClick", title: "Tap to click", short: "Tap to click",
                detail: "One light tap clicks at once. No pressing, no delay.",
                symbol: "hand.tap", path: \.tapToClick),
        Toggle_(key: "multiTap", title: "Double and triple tap", short: "Double tap",
                detail: "Two taps open a folder or select a word. Three select a line.",
                symbol: "hand.tap.fill", path: \.multiTap),
        Toggle_(key: "tapDrag", title: "Tap, tap and drag", short: "Tap and drag",
                detail: "Tap, put your finger straight back down and slide. The item drops the moment you lift.",
                symbol: "hand.draw", path: \.tapDrag),
        Toggle_(key: "rightClick", title: "Two-finger tap to right-click", short: "Right-click",
                detail: "Tap with two fingers to open the menu. Ignored at the end of a scroll.",
                symbol: "hand.point.up.left", path: \.rightClick),
    ]
    static let system = [
        Toggle_(key: "finderKeys", title: "Return opens, Delete goes back", short: "Return, Delete",
                detail: "As in Windows Explorer. Renaming, search and \u{2318}Delete still work as usual.",
                symbol: "folder", path: \.finderKeys),
        Toggle_(key: "raiseDoubleClick", title: "More time for double-clicks", short: "Easy double-click",
                detail: "Finder then accepts double-taps up to 0.5 s apart. Restart Finder once after turning it on. Turning it off keeps the 0.5 s; change that in System Settings.",
                symbol: "cursorarrow.click.2", path: \.raiseDoubleClick),
    ]
    static let cut = [
        Toggle_(key: "finderCut", title: "\u{2318}X and \u{2318}V move files", short: "\u{2318}X and \u{2318}V",
                detail: "Finder does the move, so \u{2318}Z undoes it. In text, both keys work as usual.",
                symbol: "scissors", path: \.finderCut),
        Toggle_(key: "cutPill", title: "Show what\u{2019}s cut", short: "Cut pill",
                detail: "A small pill lists the files waiting to be pasted. It opens where the shelf does: under the notch, or the place you pick on the Shelf page. Its \u{00D7} cancels the cut.",
                symbol: "rectangle.topthird.inset.filled", path: \.cutPill),
        Toggle_(key: "cutPillFull", title: "Open the pill full size", short: "Full-size pill",
                detail: "Off: it starts small, showing only how many items are cut. Its arrow switches between the two.",
                symbol: "arrow.up.left.and.arrow.down.right", path: \.cutPillFull),
    ]
    static let ripple = Toggle_(key: "tapRipple", title: "Show a ripple where you tap", short: "Tap ripple",
                                detail: "It spreads from the pointer in any app. A two-finger tap makes two.",
                                symbol: "dot.radiowaves.left.and.right", path: \.tapRipple)
    static let shelf = Toggle_(key: "shelf", title: "Open the shelf when I drag files", short: "Shelf",
                               detail: "It stays open with your files, in every app, until you take them out.",
                               symbol: "tray", path: \.shelf)
    static let pathKey = Toggle_(key: "pathKey", title: "\u{2318}G opens it", short: "\u{2318}G",
                                 detail: "In Finder and in upload and save windows. Not while you rename a file.",
                                 symbol: "keyboard", path: \.pathKey)
    static let all = gestures + system + cut + [ripple, shelf, pathKey]
    /// The menu's tiles, by heading; the pill's switches stay on its page.
    static let trackpadTiles = gestures, finderTiles = [system[0], cut[0]], macTiles = [system[1]]
    static let quick = trackpadTiles + finderTiles + macTiles

    static func load() {
        let standard = Features()
        UserDefaults.standard.register(defaults: Dictionary(uniqueKeysWithValues: all.map { ($0.key, standard[keyPath: $0.path]) } + [(menuIconKey, true), (Updater.dailyKey, true)]))
        for t in all { features[keyPath: t.path] = UserDefaults.standard.bool(forKey: t.key) }
        if !UserDefaults.standard.bool(forKey: "looksCarriedOver") {
            for look in Look.every { for (key, value) in look.carriedOver(from: { UserDefaults.standard.object(forKey: $0) as? Double }) { UserDefaults.standard.set(value, forKey: key) } }
            UserDefaults.standard.set(true, forKey: "looksCarriedOver")
        }
        for c in Choice.all { c.apply(UserDefaults.standard.object(forKey: c.key) as? Double) }
        Shelf.shared.sync()
    }

    static func set(_ c: Choice, _ value: Double) {
        UserDefaults.standard.set(value, forKey: c.key)
        c.apply(value)
        if Choice.ripple.contains(where: { $0.key == c.key }) { TapRipple.shared.preview() }
        if c.key == Choice.shelfPlace.key { CutPill.shared.placeChanged() }
    }

    /// Where the user put the side bar or the floating pill (see ShelfPlace.standardSpot).
    static func spotKey(_ place: ShelfPlace) -> String { "shelfSpot\(place.rawValue)" }
    static func spot(_ place: ShelfPlace) -> CGPoint {
        UserDefaults.standard.string(forKey: spotKey(place)).map(NSPointFromString) ?? place.standardSpot
    }
    static func setSpot(_ p: CGPoint, _ place: ShelfPlace) { UserDefaults.standard.set(NSStringFromPoint(p), forKey: spotKey(place)) }

    /// The user's own ripple color, 0xRRGGBB.
    static let ownRippleKey = "rippleOwnColor", ownRippleStandard = 0xE0457B
    static var ownRippleColor: Int { UserDefaults.standard.object(forKey: ownRippleKey) as? Int ?? ownRippleStandard }
    /// The user's own two colors in a Look, until they pick them.
    static let ownLookColors = [0x3A5BC7, 0xE0457B]
    static func reset(_ look: Look) {
        for c in look.all { UserDefaults.standard.removeObject(forKey: c.key); c.apply(nil) }
        for key in look.ownKeys { UserDefaults.standard.removeObject(forKey: key) }
    }
    static func resetRipple() {
        for c in Choice.ripple { UserDefaults.standard.removeObject(forKey: c.key); c.apply(nil) }
        UserDefaults.standard.removeObject(forKey: ownRippleKey)
        TapRipple.shared.preview()
    }

    /// Every switch and choice back to how TouchSnap came. The right-click menu has its own reset.
    static func resetAll() {
        for key in keys { UserDefaults.standard.removeObject(forKey: key) }
        loadEverywhere()
    }

    /// Where every switch and choice is saved.
    private static let keys = all.map(\.key) + Choice.all.map(\.key) + ShelfPlace.allCases.map(spotKey) + Look.every.flatMap(\.ownKeys)
        + [ownRippleKey, menuIconKey, Updater.dailyKey]

    /// All settings and the right-click menu in one property list, for a new Mac.
    static func backup(of d: UserDefaults = .standard, menu: RCSettings) throws -> Data {
        let saved = (keys + [MenuIconSection.ownKey]).compactMap { key in d.object(forKey: key).map { (key, $0) } }
        return try PropertyListSerialization.data(fromPropertyList: ["settings": Dictionary(uniqueKeysWithValues: saved),
                                                                     "rightClickMenu": JSONEncoder().encode(menu)], format: .xml, options: 0)
    }

    /// Puts a backup back. Only names and kinds of values TouchSnap saves itself are taken from the file; what isn't in it gets its standard.
    static func restore(_ data: Data, to d: UserDefaults = .standard) throws -> RCSettings {
        guard let file = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let settings = file["settings"] as? [String: Any], let menu = file["rightClickMenu"] as? Data else { throw CocoaError(.fileReadCorruptFile) }
        let rightClick = try JSONDecoder().decode(RCSettings.self, from: menu)  // before anything changes
        for key in keys + [MenuIconSection.ownKey] {
            if let value = settings[key], value is NSNumber || value is String { d.set(value, forKey: key) } else { d.removeObject(forKey: key) }
        }
        return rightClick
    }

    /// After many settings changed at once.
    static func loadEverywhere() {
        load()
        CutBoard.shared.pillSwitched()
        (NSApp.delegate as? AppDelegate)?.updateIcon()
        Engine.shared.restartPressGuard()
        Engine.shared.raiseDoubleClickNow()
    }

    static func set(_ t: Toggle_, _ on: Bool) {
        UserDefaults.standard.set(on, forKey: t.key)
        features[keyPath: t.path] = on
        if [\Features.finderKeys, \.finderCut, \.pathKey].contains(t.path) {
            load()  // all as saved: the engine may have paused them (PressGuard.recover)
            Engine.shared.restartPressGuard()
        }
        if t.path == \Features.finderCut && !on { CutBoard.shared.clear() }
        if t.path == \Features.cutPill { CutBoard.shared.pillSwitched() }
        if t.path == \Features.shelf { Shelf.shared.sync() }
        if t.path == \Features.raiseDoubleClick && on { Engine.shared.raiseDoubleClickNow() }
    }

    private static let menuIconKey = "showMenuIcon"
    static var showMenuIcon: Bool { UserDefaults.standard.bool(forKey: menuIconKey) }

    static func setShowMenuIcon(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: menuIconKey)
        (NSApp.delegate as? AppDelegate)?.updateIcon()
    }

    /// `closeMenu`: an alert or System Settings can’t show over an open menu.
    static func setStartAtLogin(_ on: Bool, closeMenu: () -> Void = {}) {
        let service = SMAppService.mainApp
        do {
            if on { try service.register() } else { try service.unregister() }
        } catch {
            closeMenu()
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                let alert = NSAlert()
                alert.messageText = "Couldn't change Start at Login"
                alert.informativeText = "\(error.localizedDescription)\n\nMove TouchSnap to the Applications folder and try again, or add it in System Settings \u{203A} General \u{203A} Login Items."
                alert.runModal()
            }
        }
        if service.status == .requiresApproval {
            closeMenu()
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    static var startAtLogin: Bool { SMAppService.mainApp.status == .enabled }
}

/// The three things that must be right for Tapwise to work, read live.
enum SetupCheck {
    static var accessibilityGranted: Bool { AXIsProcessTrusted() && Engine.shared.trusted }
    /// macOS's own "Tap to click" is on: every tap would click twice.
    static var macTapToClickOn: Bool { trackpadPref("Clicking") }
    /// macOS "Use trackpad for dragging" (with or without drag lock) delays
    /// every tap and holds drags after lifting.
    static var macDraggingOn: Bool { trackpadPref("Dragging") || trackpadPref("DragLock") }
    static var allGood: Bool { accessibilityGranted && !macTapToClickOn && !macDraggingOn }

    private static func trackpadPref(_ key: String) -> Bool {
        ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"].contains { domain in
            CFPreferencesAppSynchronize(domain as CFString)
            return (CFPreferencesCopyAppValue(key as CFString, domain as CFString) as? Int) == 1
        }
    }

    static func open(_ pane: String) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(pane)")!) }
    static let accessibilityPane = "com.apple.preference.security?Privacy_Accessibility"
    /// macOS 27.3 renamed the Accessibility permission (same link, same list); "Accessibility" is now a different list.
    static let permissionName = ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)) ? "System & App Protection Override" : "Accessibility"
    static let trackpadPane = "com.apple.Trackpad-Settings.extension"
    static let pointerControlPane = "com.apple.preference.universalaccess?Mouse"
}

/// The status line shown at the top of the menu and the window.
struct StatusInfo {
    let title: String, detail: String, color: NSColor

    static var current: StatusInfo {
        let engine = Engine.shared
        if engine.paused { return .init(title: "Paused", detail: "macOS handles the trackpad as usual", color: .systemGray) }
        switch engine.status {
        case .unsupported:
            return .init(title: "This macOS isn\u{2019}t supported yet",
                         detail: "It changed how apps read the trackpad, so taps are off. A TouchSnap update may fix it", color: .systemRed)
        case .starting, .paused: return .init(title: "Starting\u{2026}", detail: "Looking for your trackpad", color: .systemGray)
        case .otherCopyRunning:
            return .init(title: "Off: another copy of TouchSnap is running",
                         detail: "Quit the other copy; this one takes over within a second", color: .systemRed)
        case .noTrackpad:
            return .init(title: "No trackpad found", detail: "TouchSnap attaches as soon as one connects", color: .systemOrange)
        case .needsAccessibility:
            return .init(title: "Needs \(SetupCheck.permissionName) permission", detail: "Taps won't work until you allow it. Already on? Remove TouchSnap with \u{2212} and add it again", color: .systemOrange)
        case .running:
            let pad = engine.trackpads ?? "Trackpad"
            if !SetupCheck.allGood { return .init(title: "On, but setup isn't finished", detail: pad, color: .systemOrange) }
            if engine.finderKeysPaused {
                return .init(title: "On, but Finder keys are paused",
                             detail: "macOS said they were slowing typing. Quit and reopen TouchSnap to turn them back on",
                             color: .systemOrange)
            }
            guard let last = engine.lastGesture else {
                return .init(title: "TouchSnap is on", detail: "\(pad) \u{00B7} tap anywhere to try it", color: Theme.nsGreen)
            }
            return .init(title: "TouchSnap is on", detail: "\(pad) \u{00B7} last: \(name(last.kind)) \(ago(last.secondsAgo))",
                         color: Theme.nsGreen)
        }
    }

    /// Taps click right now: not paused, and nothing in the way.
    static var tapsWork: Bool { !Engine.shared.paused && Engine.shared.status == .running }

    static var needsAttention: Bool {
        let s = Engine.shared.status
        return s == .otherCopyRunning || s == .noTrackpad || s == .unsupported || !SetupCheck.allGood || Engine.shared.finderKeysPaused
    }

    /// The state as a shape, so it never depends on color alone.
    static var symbol: String {
        Engine.shared.paused ? "pause.circle.fill" : needsAttention ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
    }

    private static func name(_ kind: GestureKind) -> String {
        switch kind {
        case .none: return ""
        case .click: return "tap"
        case .doubleClick: return "double-tap"
        case .tripleClick: return "triple-tap"
        case .drag: return "drag"
        case .rightClick: return "right-click"
        }
    }

    private static func ago(_ s: Double) -> String {
        s < 5 ? "just now" : s < 60 ? "\(Int(s)) s ago" : s < 3600 ? "\(Int(s / 60)) min ago" : "\(Int(s / 3600)) h ago"
    }
}
