import AppKit
import ApplicationServices

// macOS shows no Finder Sync items on empty space in iCloud Drive, nor on files
// inside its folders, so there the app shows the same menu itself. This finds
// what was right-clicked, through Accessibility. Any doubt gives nil: the click
// then goes to Finder as usual.

/// What was right-clicked in an iCloud Drive window.
public struct FinderSpot {
    public let folder: URL      // the window's folder
    public let selected: [URL]  // what the menu acts on; empty for empty space
    fileprivate let clicked: AXUIElement?  // nil when it's already selected
    fileprivate let view: AXUIElement

    /// Selects the clicked item, as Finder does on a right-click.
    public func select() {
        guard let clicked else { return }
        // In icon view Finder answers "success" to AXSelected but ignores it, so set the list's selection.
        if role(clicked) == kAXRowRole {
            AXUIElementSetAttributeValue(view, kAXSelectedRowsAttribute as CFString, [clicked] as CFArray)
        } else {
            AXUIElementSetAttributeValue(view, kAXSelectedChildrenAttribute as CFString, [clicked] as CFArray)
        }
    }
}

/// The folder a window shows, from one item in it; nil outside iCloud Drive. The
/// top level mixes CloudDocs with apps' folders ("<app>/Documents").
public func rcCloudFolder(ofItem path: String, home: String) -> String? {
    let root = home + "/Library/Mobile Documents/"
    guard path.hasPrefix(root) else { return nil }
    let drive = root + "com~apple~CloudDocs"
    if path == drive { return nil }
    return rcIsCloudAppFolder(path, home: home) ? drive : (path as NSString).deletingLastPathComponent
}

/// The folder around this one or this file, as Finder shows it: an app's folder in iCloud Drive is in iCloud Drive,
/// whatever its path says, and around iCloud Drive itself comes the home folder.
public func rcFolderAround(_ path: String, home: String) -> String {
    path == home + "/Library/Mobile Documents/com~apple~CloudDocs" ? home
        : rcCloudFolder(ofItem: path, home: home) ?? (path as NSString).deletingLastPathComponent
}

private func element(_ el: AXUIElement, _ name: String) -> AXUIElement? {
    guard let v = axValue(el, name), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
    return (v as! AXUIElement)
}
private func children(_ el: AXUIElement, _ name: String = kAXChildrenAttribute) -> [AXUIElement] {
    axValue(el, name) as? [AXUIElement] ?? []
}
private func role(_ el: AXUIElement) -> String { axValue(el, kAXRoleAttribute) as? String ?? "" }

/// The file an element stands for: its own URL, or one just below it (a row's name).
private func fileURL(_ el: AXUIElement, depth: Int = 3) -> URL? {
    // Finder gives file reference URLs (/.file/id=…).
    if let u = axValue(el, kAXURLAttribute) as? URL { return (u as NSURL).filePathURL }
    guard depth > 0 else { return nil }
    for c in children(el).prefix(3) { if let u = fileURL(c, depth: depth - 1) { return u } }
    return nil
}

/// Called on the event tap's thread for right-clicks in Finder, so it gives up quickly.
public func finderSpot(at p: CGPoint, finder: pid_t, home: String) -> FinderSpot? {
    askAbout(p, fallback: nil) { spot(at: p, finder: finder, home: home) }
}

private func spot(at p: CGPoint, finder: pid_t, home: String) -> FinderSpot? {
    var hit: AXUIElement?, pid: pid_t = 0
    guard AXUIElementCopyElementAtPosition(axSystemWide, Float(p.x), Float(p.y), &hit) == .success, let hit,
          AXUIElementGetPid(hit, &pid) == .success, pid == finder else { return nil }
    var chain = [hit]
    while chain.count < 12, role(chain.last!) != kAXWindowRole, let up = element(chain.last!, kAXParentAttribute) { chain.append(up) }
    let roles = chain.map(role)
    // Files live in a scroll area: not the toolbar, the path bar or the Desktop.
    // Column headers, scroll bars and a name being edited have their own menus.
    guard roles.last == kAXWindowRole, let scroll = roles.firstIndex(of: kAXScrollAreaRole),
          !roles[...scroll].contains(where: { [kAXButtonRole, kAXScrollBarRole, kAXValueIndicatorRole].contains($0) }),
          !(roles[0] == kAXTextFieldRole && axValue(hit, kAXFocusedAttribute) as? Bool == true)
    else { return nil }
    let inside = chain[..<scroll]
    let isList = { (el: AXUIElement) in [kAXListRole, kAXOutlineRole, kAXTableRole].contains(role(el)) }
    guard let list = inside.firstIndex(where: isList), let view = inside.last(where: isList) else { return nil }

    // The clicked item: the lowest element with a file, and the row or group to select.
    if let i = inside.firstIndex(where: { axValue($0, kAXURLAttribute) != nil || role($0) == kAXRowRole }) {
        guard let url = fileURL(inside[i]), let folder = rcCloudFolder(ofItem: url.path, home: home) else { return nil }
        let chosen = (children(view, kAXSelectedChildrenAttribute) + children(view, kAXSelectedRowsAttribute)).compactMap { fileURL($0) }
        // The row, or the icon's group: what sits directly in the list.
        let item = inside[max(list - 1, 0)]
        return FinderSpot(folder: URL(fileURLWithPath: folder, isDirectory: true),
                          selected: chosen.contains(url) ? chosen : [url],
                          clicked: chosen.contains(url) ? nil : item, view: view)
    }
    // Empty space: the folder of any item in this view, else the end of the path bar.
    // shortcut: an empty folder with the path bar hidden gets Finder's menu; ask Finder by
    // Apple event (one more permission) if people miss it there.
    var folder: String?
    if let first = fileURL(inside[list]) {
        folder = rcCloudFolder(ofItem: first.path, home: home)
    } else if let bar = chain[scroll...].lazy.flatMap({ children($0) }).first(where: { role($0) == kAXListRole && fileURL($0) != nil }),
              let last = children(bar).last.flatMap({ fileURL($0) }), last.hasDirectoryPath,
              (last.path + "/").hasPrefix(home + "/Library/Mobile Documents/com~") || (last.path + "/").hasPrefix(home + "/Library/Mobile Documents/iCloud~") {
        folder = last.path
    }
    return folder.map { FinderSpot(folder: URL(fileURLWithPath: $0, isDirectory: true), selected: [], clicked: nil, view: view) }
}

// MARK: Open and save windows

/// The open or save window `pid` shows, in CGEvent coordinates, and its folder when its file list has the keyboard.
/// shortcut: with the keyboard in the name field, in an empty folder or in Recents the folder stays unknown; look for the list in the window if people miss it.
public func filePicker(of pid: pid_t) -> (folder: String?, bounds: CGRect)? {
    let app = axApp(pid)
    guard let focused = element(app, kAXFocusedUIElementAttribute), let window = pickerWindow(focused, in: app, anywhere: true) else { return nil }
    var at = CGPoint.zero, size = CGSize.zero
    guard let p = axValue(window.el, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(), AXValueGetValue(p as! AXValue, .cgPoint, &at),
          let s = axValue(window.el, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID(), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
    let home = NSHomeDirectory()
    let folders = Set((FINDER_FILE_VIEW_ROLES.contains(role(focused)) ? children(focused).prefix(3) : []).compactMap { fileURL($0) }.map { rcFolderAround($0.path, home: home) })
    return (folders.count == 1 ? folders.first : nil, CGRect(origin: at, size: size))
}

/// The open or save window of `app` that a file list or text field is in, else nil; with `anywhere` a button or anything else too. `ask` reads an attribute.
func pickerWindow(_ focused: AXUIElement, in app: AXUIElement, anywhere: Bool = false, ask: (AXUIElement, String) -> CFTypeRef? = axValue) -> (el: AXUIElement, kind: FilePicker)? {
    let window: AXUIElement?
    switch ask(focused, kAXRoleAttribute) as? String {
    case let role? where FINDER_FILE_VIEW_ROLES.contains(role):
        var el = focused
        for _ in 0..<30 {  // up to the window or sheet the list is in
            guard let up = ask(el, kAXParentAttribute), CFGetTypeID(up) == AXUIElementGetTypeID() else { return nil }
            el = up as! AXUIElement
            if [kAXWindowRole, kAXSheetRole].contains(ask(el, kAXRoleAttribute) as? String) { break }
        }
        window = el
    case let role where anywhere || role == kAXTextFieldRole:  // the name or the search field. Text fields are everywhere, and deep in web pages: one question.
        // To the app: on macOS 27.4 a text field in these windows doesn't know its own window.
        window = ask(app, kAXFocusedWindowAttribute).flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    default: return nil
    }
    guard let window, let kind = (ask(window, kAXIdentifierAttribute) as? String).flatMap(FilePicker.init) else { return nil }
    return (window, kind)
}

private func axApp(_ pid: pid_t) -> AXUIElement {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.2)
    return app
}

/// What has the keyboard in an app.
public func focusedElement(of pid: pid_t) -> AXUIElement? { element(axApp(pid), kAXFocusedUIElementAttribute) }

/// Waits up to two seconds until a text field other than `old` has the keyboard. Not on the main thread.
public func waitForTextField(in pid: pid_t, after old: AXUIElement) -> Bool {
    let end = Date() + 2
    while Date() < end {
        if let now = focusedElement(of: pid), role(now) == kAXTextFieldRole, !CFEqual(old, now) { return true }
        Thread.sleep(forTimeInterval: 0.05)
    }
    return false
}
