import AppKit

/// Where the shelf opens, and the ⌘X pill with it (Choice.shelfPlace).
public enum ShelfPlace: Int, CaseIterable {
    case notch, side, floating
    public static var current: ShelfPlace { ShelfPlace(rawValue: Int(features.shelfPlace)) ?? .notch }
    /// Where it is until the user drags it, as a part of the free screen: 0,0 is the bottom left.
    public var standardSpot: CGPoint { self == .side ? CGPoint(x: 1, y: 0.5) : CGPoint(x: 0.5, y: 0) }
}

/// The shelf's colors (Choice.shelfColor): none, black, or a RippleColor. Always a dark shade, so its cream words read on every one.
public enum ShelfLook {
    /// Clear, where the style can be: a solid shelf stays black.
    public static let none = -2.0
    public static let black = -1.0
    static let colors: [(label: String, value: Double)] = [("No color", none), ("Black", black)] + (RippleColor.named + [.own]).map { ($0.title, Double($0.rawValue)) }

    /// The glass, the blur and the solid shelf are `deep`; a gradient is brighter.
    public static func shade(_ color: Double, own: Int, deep: Bool) -> Int {
        guard let c = RippleColor(rawValue: Int(color)) else { return 0 }
        return c.tint(deep ? 0x053320 : 0x0A5439, own: own)
    }
    /// Its icons, "Drag all" and the edge that lights up.
    public static func accent(_ color: Double, own: Int) -> Int { (RippleColor(rawValue: Int(color)) ?? .green).tint(0xA5F3CB, own: own) }
}

/// Where a pill of this size goes. The edge it is attached to stays put while its size changes: the top at the notch,
/// a side of the screen, or for the floating pill the edges nearest to the screen's: it grows towards the middle.
public func pillRect(_ size: CGSize, _ place: ShelfPlace, spot: CGPoint, in area: CGRect) -> CGRect {
    func within(_ v: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat { max(low, min(high, v)) }
    var r = CGRect(origin: .zero, size: size)
    switch place {
    case .notch:
        r.origin = CGPoint(x: area.midX - size.width / 2, y: area.maxY - size.height)
    case .side:  // away from the corners, so it has room to grow
        r.origin = CGPoint(x: spot.x < 0.5 ? area.minX : area.maxX - size.width, y: area.minY + area.height * within(spot.y, 0.3, 0.7) - size.height / 2)
    case .floating:
        let x = area.minX + area.width * spot.x, y = area.minY + area.height * spot.y
        r.origin = CGPoint(x: within(x - (spot.x < 1 / 3 ? 0 : spot.x > 2 / 3 ? size.width : size.width / 2), area.minX + 8, area.maxX - 8 - size.width),
                           y: spot.y < 0.5 ? max(y, area.minY + 8) : min(y, area.maxY - 8) - size.height)
    }
    if place != .notch { r.origin.y = within(r.minY, area.minY, max(area.minY, area.maxY - size.height)) }  // never past the screen, even with the most in it
    return r
}

/// The spot of a pill that was let go here.
public func pillSpot(_ r: CGRect, _ place: ShelfPlace, in area: CGRect) -> CGPoint {
    let y = place == .side ? r.midY : r.midY < area.midY ? r.minY : r.maxY, middle = (r.midX - area.minX) / area.width
    let x = place == .side || (1 / 3...2 / 3).contains(middle) ? r.midX : middle < 0.5 ? r.minX : r.maxX
    return CGPoint(x: min(max((x - area.minX) / area.width, 0), 1), y: min(max((y - area.minY) / area.height, 0), 1))
}

/// The shelf after a drop: the newest files first, nothing twice.
public func shelfAdding(_ new: [URL], to old: [URL]) -> [URL] {
    var seen = Set<String>()
    return (new + old).filter { seen.insert($0.standardizedFileURL.path).inserted }  // .path drops a folder's last "/"
}

/// A drag of files has begun: something new came onto the drag pasteboard since the button went down.
/// It still holds the last drag's files while a window is being moved, so the types alone say nothing.
public func isFileDrag(countAtPress: Int, count: Int, types: [String]) -> Bool {
    count != countAtPress && types.contains("public.file-url")
}

/// macOS soon deletes a file from its hidden temporary folder, such as a new screenshot dragged from
/// its floating preview: a copy goes on the Desktop, and the shelf keeps that one.
/// Nil: the copy failed, because the disk is full or macOS doesn't let TouchSnap use the Desktop.
public func shelfKeeping(_ url: URL, temporary: [String] = ["/var/folders/", "/private/var/folders/"],
                         desktop: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")) -> URL? {
    guard temporary.contains(where: url.path.hasPrefix) else { return url }
    let copy = rcUniqueURL(in: desktop, base: url.deletingPathExtension().lastPathComponent,
                           ext: url.pathExtension.isEmpty ? nil : url.pathExtension, exists: rcExists)
    return (try? FileManager.default.copyItem(at: url, to: copy)) == nil ? nil : copy
}

/// What the shelf says for a moment about what just happened.
public enum ShelfNote: Equatable {
    /// `saved`: how many of them were copied to the Desktop (see shelfKeeping).
    case kept(Int, saved: Int = 0), missing(Int), copied(Int), moved(Int, byFinder: Bool)
    /// So many are on the shelf, but only until macOS deletes them (see shelfKeeping).
    case unsaved(Int)
    /// Another place was picked in the settings.
    case here(ShelfPlace)

    public var title: String {
        switch self {
        case .kept(let n, _): return "Kept \(n) \(n == 1 ? "item" : "items")"
        case .unsaved(let n): return n == 1 ? "Couldn\u{2019}t save a copy" : "Couldn\u{2019}t save \(n) copies"
        case .missing(let n): return n == 1 ? "1 item is no longer there" : "\(n) items are no longer there"
        case .copied(let n): return "Copied \(n) \(n == 1 ? "item" : "items")"
        case .moved(let n, _): return "Moved \(n) \(n == 1 ? "item" : "items")"
        case .here: return "The shelf opens here"
        }
    }
    public var detail: String? {
        switch self {
        case .kept(_, let saved) where saved > 0: return saved == 1 ? "A copy is saved on your Desktop" : "\(saved) copies are saved on your Desktop"
        case .unsaved(let n): return n == 1 ? "Drag it out now, or you lose it" : "Drag them out now, or you lose them"
        case .copied(let n): return n == 1 ? "The original stays in its folder" : "The originals stay in their folder"
        case .moved(_, byFinder: true): return "\u{2318}Z in Finder to undo"
        case .here(.side): return "Drag it up, down or to the other side"
        case .here(.floating): return "Drag it where you like"
        default: return nil
        }
    }
}

/// `kept`: what shelfKeeping made of each of the dropped `files`.
public func shelfNote(dropped files: [URL], kept: [URL?]) -> ShelfNote {
    let unsaved = kept.filter { $0 == nil }.count
    return unsaved > 0 ? .unsaved(unsaved) : .kept(files.count, saved: zip(files, kept).filter { $0 != $1 }.count)
}

/// `dragged` files were let go somewhere, and `gone` of them left their folder. What the app there answered isn't
/// enough: Finder can still ask about a name that is taken. Nil: neither moved nor copied, such as a path typed in Terminal.
public func shelfNote(dragged: Int, gone: Int, copied: Bool, byFinder: Bool) -> ShelfNote? {
    gone > 0 ? .moved(gone, byFinder: byFinder) : copied ? .copied(dragged) : nil
}

/// Which files let go somewhere stay on the shelf: the ones Finder took to move but that are still in their folder,
/// because it asks about a name that is taken, or was told to stop. Other apps read a file where it is.
public func shelfStaying(_ dragged: [URL], answer: NSDragOperation, byFinder: Bool, exists: (URL) -> Bool = rcExists) -> [URL] {
    byFinder && answer.isDisjoint(with: [.copy, .link]) ? dragged.filter(exists) : []
}

/// The app whose window (or desktop) is under this point, in CGEvent coordinates. Menus, the pill and a dragged picture don't count.
public func appUnder(_ p: CGPoint) -> pid_t? {
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    let window = list.first { w in
        guard let layer = w[kCGWindowLayer as String] as? Int, layer <= 0, let d = w[kCGWindowBounds as String] as? NSDictionary,
              let b = CGRect(dictionaryRepresentation: d) else { return false }
        return b.contains(p)
    }
    return window?[kCGWindowOwnerPID as String] as? pid_t
}

/// An app's window in front, in CGEvent coordinates. Tiny ones are tooltips and the like. Of Finder's tabs, the one
/// that shows: AppleScript knows it by the same `id`, but calls the first tab the front one.
public func frontWindow(of pid: pid_t) -> (id: Int, bounds: CGRect)? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.lazy.filter { $0[kCGWindowLayer as String] as? Int == 0 && $0[kCGWindowOwnerPID as String] as? pid_t == pid }
        .compactMap { w in
            guard let id = w[kCGWindowNumber as String] as? Int, let b = w[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: b).map { (id, $0) }
        }
        .first { $0.1.width > 200 && $0.1.height > 100 }
}
