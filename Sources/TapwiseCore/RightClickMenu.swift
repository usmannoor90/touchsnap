import AppKit

/// What a click on each menu item calls: the Finder extension, and the app for
/// its own menu in iCloud Drive (see FinderSpot).
@objc public protocol RCMenuHandler {
    func newFile(_ sender: AnyObject?)
    func newFolder(_ sender: AnyObject?)
    func copyPath(_ sender: AnyObject?)
    func copyName(_ sender: AnyObject?)
    func cut(_ sender: AnyObject?)
    func paste(_ sender: AnyObject?)
    func hiddenFiles(_ sender: AnyObject?)
    func openIn(_ sender: AnyObject?)
    func chooseApp(_ sender: AnyObject?)
}

private let selectors: [RCAction: Selector] = [
    .newFile: #selector(RCMenuHandler.newFile(_:)), .newFolder: #selector(RCMenuHandler.newFolder(_:)),
    .copyPath: #selector(RCMenuHandler.copyPath(_:)), .copyName: #selector(RCMenuHandler.copyName(_:)),
    .cut: #selector(RCMenuHandler.cut(_:)), .paste: #selector(RCMenuHandler.paste(_:)),
    .hiddenFiles: #selector(RCMenuHandler.hiddenFiles(_:)),
]

/// The right-click menu for `selected`, or for empty space when nothing is. nil
/// when it would be empty. `target` stays nil in the extension, where Finder
/// calls its principal class. Built without disk reads: Finder waits for it.
public func rcBuildMenu(_ settings: RCSettings, selected: [URL], cutCount: Int,
                        openCheck: RCOpenCheck, target: RCMenuHandler? = nil) -> NSMenu? {
    // From the URLs alone (hasDirectoryPath).
    let files = selected.filter { !$0.hasDirectoryPath }
    let place: RCPlace = selected.isEmpty ? .empty : files.isEmpty ? .folder : .file
    // What each app must open: the window's folder, or every selected item.
    let kinds = selected.isEmpty ? [RCOpenCheck.folder] : selected.map { $0.hasDirectoryPath ? RCOpenCheck.folder : $0.pathExtension }
    var (items, more) = settings.menu(at: place, extensions: files.map(\.pathExtension)) { openCheck.canOpen($0, kinds: kinds) }
    // New items go into one folder: not offered on several folders at once.
    if place == .folder, selected.count > 1 {
        items.removeAll { $0 == .action(.newFile) || $0 == .action(.newFolder) || $0 == .action(.paste) }
    }
    // The extension can't send more than this to the app; the app's own menu (`target` set) has no limit.
    let tooMany = target == nil && selected.count > RCRequest.maxItems
    if tooMany {
        items.removeAll { if case .app = $0 { return true } else { return $0 == .action(.cut) } }
    }
    if cutCount == 0 { items.removeAll { $0 == .action(.paste) } }

    let m = NSMenu(title: "")
    for item in items {
        switch item {
        case .action(let a):
            let i = NSMenuItem(title: a.title, action: selectors[a], keyEquivalent: "")
            i.target = target
            i.image = settings.icons.icon(a.symbol, for: a)
            if a == .paste, cutCount > 1 { i.title = "Paste \(cutCount) Items Here" }
            if a == .newFile {
                guard let sub = newFileMenu(settings, target) else { continue }
                i.action = nil
                i.submenu = sub
            }
            m.addItem(i)
        case .app(let app):
            m.addItem(appItem(app, title: item.title, settings, target))
        }
    }
    if settings.enabled, !tooMany, !more.isEmpty || settings.showChooseApp {
        let i = NSMenuItem(title: "Open in", action: nil, keyEquivalent: "")
        i.image = settings.icons.icon(RCAction.openIn.symbol, for: .openIn)
        let sub = NSMenu(title: "")
        for app in more { sub.addItem(appItem(app, title: app.name, settings, target)) }
        if settings.showChooseApp {
            if !more.isEmpty { sub.addItem(.separator()) }
            let choose = NSMenuItem(title: "Choose App\u{2026}", action: #selector(RCMenuHandler.chooseApp(_:)), keyEquivalent: "")
            choose.target = target
            sub.addItem(choose)
        }
        i.submenu = sub
        m.addItem(i)
    }
    return m.items.isEmpty ? nil : m
}

private func appItem(_ app: RCApp, title: String, _ settings: RCSettings, _ target: RCMenuHandler?) -> NSMenuItem {
    let i = NSMenuItem(title: title, action: #selector(RCMenuHandler.openIn(_:)), keyEquivalent: "")
    i.target = target
    if settings.icons.style != .none { i.image = icon(app.path) }
    // Finder copies menu items across processes: only the tag survives.
    i.tag = settings.apps.firstIndex(of: app)!
    return i
}

private var icons: [String: NSImage] = [:]

/// The app's own icon at menu size, cached: Finder waits for the menu. Drawn small, because macOS gives an icon
/// in 32 sizes, up to 1024 pixels, and Finder would be sent them all: the extension reached 320 MB.
/// 16 and 32 pixels: macOS draws these sizes specially, and an ordinary and a Retina screen showed them before.
private func icon(_ path: String) -> NSImage {
    if let i = icons[path] { return i }
    let full = NSWorkspace.shared.icon(forFile: path)
    let i = rcPicture(16, 32) { full.draw(in: NSRect(x: 0, y: 0, width: 16, height: 16)) }
    icons[path] = i
    return i
}

/// New File tags from here on are the user's own types, by position.
private let customTag = 1000

/// Grouped like QuickRight's: a greyed heading per group, an icon per type.
private func newFileMenu(_ settings: RCSettings, _ target: RCMenuHandler?) -> NSMenu? {
    let sub = NSMenu(title: RCAction.newFile.title)
    func heading(_ title: String) {
        // Disabled item as heading: NSMenuItem.sectionHeader needs macOS 14.
        let h = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        h.isEnabled = false
        sub.addItem(h)
    }
    func type(_ title: String, _ symbol: String, _ tag: Int) {
        let n = sub.items.filter(\.isEnabled).count
        let i = NSMenuItem(title: title, action: #selector(RCMenuHandler.newFile(_:)), keyEquivalent: "")
        i.target = target
        i.image = settings.icons.icon(symbol, for: .newFile, type: n)
        i.tag = tag  // Finder copies menu items across processes: only the tag survives.
        sub.addItem(i)
    }
    for g in RCFileGroup.allCases {
        let types = settings.newFileTypes(in: g)
        guard !types.isEmpty else { continue }
        heading(g.title)
        for t in types { type(t.title, t.symbol, RCFileType.allCases.firstIndex(of: t)!) }
    }
    if !settings.customFileTypes.isEmpty {
        heading("Your Types")
        for (n, e) in settings.customFileTypes.enumerated() { type("\(e.uppercased()) File (.\(e))", "doc", customTag + n) }
    }
    return sub.items.isEmpty ? nil : sub
}

/// The request option for a clicked New File type.
public func rcNewFileOption(tag: Int, _ settings: RCSettings) -> String? {
    if RCFileType.allCases.indices.contains(tag) { return RCFileType.allCases[tag].rawValue }
    let n = tag - customTag
    return settings.customFileTypes.indices.contains(n) ? "ext:" + settings.customFileTypes[n] : nil
}

/// Where new items go: the one right-clicked folder, else the window's folder.
public func rcCreateTarget(selected: [URL], folder: URL?) -> URL? {
    selected.count == 1 && selected[0].hasDirectoryPath ? selected[0] : folder
}

/// Copy Path: one path per line, Windows-style with ⌥ held.
public func rcCopyPaths(_ urls: [URL], windows: Bool) {
    rcCopyText(urls.map { windows ? rcWindowsPath($0.path) : $0.path }.joined(separator: "\n"))
}

public func rcCopyText(_ s: String) {
    guard !s.isEmpty else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
}
