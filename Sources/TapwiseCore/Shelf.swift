import AppKit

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
public func shelfKeeping(_ url: URL, temporary: [String] = ["/var/folders/", "/private/var/folders/"],
                         desktop: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")) -> URL {
    guard temporary.contains(where: url.path.hasPrefix) else { return url }
    let copy = rcUniqueURL(in: desktop, base: url.deletingPathExtension().lastPathComponent,
                           ext: url.pathExtension.isEmpty ? nil : url.pathExtension, exists: rcExists)
    return (try? FileManager.default.copyItem(at: url, to: copy)) == nil ? url : copy
}

/// What the shelf says for a moment about what just happened.
public enum ShelfNote: Equatable {
    /// `saved`: how many of them were copied to the Desktop (see shelfKeeping).
    case kept(Int, saved: Int = 0), missing(Int), copied(Int), moved(Int, byFinder: Bool)

    public var title: String {
        switch self {
        case .kept(let n, _): return "Kept \(n) \(n == 1 ? "item" : "items")"
        case .missing(let n): return n == 1 ? "1 item is no longer there" : "\(n) items are no longer there"
        case .copied(let n): return "Copied \(n) \(n == 1 ? "item" : "items")"
        case .moved(let n, _): return "Moved \(n) \(n == 1 ? "item" : "items")"
        }
    }
    public var detail: String? {
        switch self {
        case .kept(_, let saved) where saved > 0: return saved == 1 ? "A copy is saved on your Desktop" : "\(saved) copies are saved on your Desktop"
        case .copied(let n): return n == 1 ? "The original stays in its folder" : "The originals stay in their folder"
        case .moved(_, byFinder: true): return "\u{2318}Z in Finder to undo"
        default: return nil
        }
    }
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
