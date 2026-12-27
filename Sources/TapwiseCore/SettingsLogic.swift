import Foundation

/// The TouchSnap window's pages, one job each. The raw value is the sidebar title.
public enum SettingsPage: String, CaseIterable {
    case general = "General"
    case tapping = "Tapping", dragging = "Dragging", rightClick = "Right-Click", ripple = "Tap Ripple", tryIt = "Try It"
    case keys = "Keys", cutPaste = "Cut & Paste", shelf = "Shelf", rightClickMenu = "Right-Click Menu", goToPath = "Go to Path"
    case appearance = "Appearance", about = "About & Help"

    /// The page saved last time, with the 2.0–2.7 page names mapped to their nearest page.
    /// Nothing saved: General (setup) until setup is done, then Tapping.
    public init(stored: String?, setupDone: Bool) {
        if let stored, let page = SettingsPage(rawValue: stored) { self = page; return }
        switch stored {
        case "Trackpad", "Gestures": self = .tapping
        case "Finder", "Finder & System": self = .rightClickMenu
        case "LiftDrop", "Get Started": self = .general
        case "About": self = .about
        default: self = setupDone ? .tapping : .general
        }
    }
}

/// The sidebar's headings, in order. General sits on top with no heading.
public enum SettingsGroup: String, CaseIterable {
    case start = "", trackpad = "Trackpad", finder = "Finder", app = "TouchSnap"

    public var pages: [SettingsPage] {
        switch self {
        case .start: return [.general]
        case .trackpad: return [.tapping, .dragging, .rightClick, .ripple, .tryIt]
        case .finder: return [.keys, .cutPaste, .shelf, .rightClickMenu, .goToPath]
        case .app: return [.appearance, .about]
        }
    }
}

/// Something in macOS that stops TouchSnap working well, in the order to fix it.
public enum SetupIssue: CaseIterable { case accessibility, macTapToClick, macDragging }

public func setupIssues(granted: Bool, macTapToClickOn: Bool, macDraggingOn: Bool) -> [SetupIssue] {
    SetupIssue.allCases.filter {
        switch $0 {
        case .accessibility: return !granted
        case .macTapToClick: return macTapToClickOn
        case .macDragging: return macDraggingOn
        }
    }
}

/// Whether the app may quit and open again by itself. Taps stop for about two seconds, so only after ten without any
/// input once the settings (`window`) were open, or five minutes after the menu and the boxes, which come far more often.
/// And only when nothing would be forgotten: `working` is false while paused or not set up, `moves` are Paste Here's.
public func canStartFresh(working: Bool, updating: Bool, boxOpen: Bool, cut: Int, shelved: Int, moves: Int, buttonDown: Bool, window: Bool, idle: Double) -> Bool {
    working && !updating && !boxOpen && cut == 0 && shelved == 0 && moves == 0 && !buttonDown && idle > (window ? 10 : 300)
}
