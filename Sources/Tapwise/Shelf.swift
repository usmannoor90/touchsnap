import AppKit
import os
import SwiftUI
import TapwiseCore
import UniformTypeIdentifiers

private let shelfLog = Logger(subsystem: "io.github.usmannoor90.Tapwise", category: "finder")

/// A place to park files: drop them at the top of the screen, go somewhere else, drag them out.
/// It only remembers where they are. The app they are dropped on moves or copies them, as with any drag.
final class Shelf: NSObject, ObservableObject, NSDraggingSource {
    static let shared = Shelf()
    /// Newest first. Forgotten on quit; the files themselves never leave their folder for this.
    @Published private(set) var items: [URL] = []
    private var watch: Any?
    private var countAtPress = 0
    private var lastLook = 0.0
    private var dragEnd: Timer?
    private var leaving: [URL] = []
    private var landing: (() -> Void)?  // files just let go: takes them off the shelf and says what became of them
    private var leaveWatch: Timer?

    /// Follows its switch: off, it watches nothing and holds nothing.
    func sync() {
        if features.shelf, watch == nil {
            watch = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged]) { [weak self] in self?.look($0) }
        } else if !features.shelf, let w = watch {
            NSEvent.removeMonitor(w)
            watch = nil
            endDrag()
            set([])
        }
    }

    /// Something is being dragged in another app. If it is files, show where to drop them.
    private func look(_ e: NSEvent) {
        let pb = NSPasteboard(name: .drag)
        if e.type == .leftMouseDown { countAtPress = pb.changeCount; return }
        guard dragEnd == nil, !Engine.shared.paused, e.timestamp - lastLook > 0.05 else { return }
        lastLook = e.timestamp
        guard isFileDrag(countAtPress: countAtPress, count: pb.changeCount, types: pb.types?.map(\.rawValue) ?? []) else { return }
        CutPill.shared.catching(true)
        // The other app gets the mouse-up, so look for it. A tap-drag's button is not a real one: ask for both kinds.
        dragEnd = every(0.1) { [weak self] look in
            guard !CGEventSource.buttonState(.combinedSessionState, button: .left) else { return }
            look.invalidate()
            // Let go above the place: it waits for the files, or for macOS to say the drag is over. That can take
            // seconds on a busy Mac, and with the place gone they land in the window below.
            self?.dragEnd = every(CutPill.shared.isUnderPointer ? 3 : 0.3) { _ in self?.endDrag() }
        }
    }

    fileprivate func endDrag() {
        dragEnd?.invalidate()
        dragEnd = nil
        CutPill.shared.catching(false)
    }

    func add(_ urls: [URL]) {
        let kept = urls.map { shelfKeeping($0) }
        set(shelfAdding(kept, to: items), .kept(urls.count, saved: zip(urls, kept).filter { $0 != $1 }.count))
        endDrag()
    }

    /// Off the shelf; the file stays where it is.
    func remove(_ urls: [URL]) { set(items.filter { !urls.contains($0) }) }

    /// Files moved or deleted meanwhile can't be dragged any more.
    func dropMissing() {
        landing?()
        let there = items.filter(rcExists)
        if there != items { set(there, .missing(items.count - there.count)) }
    }

    private func set(_ urls: [URL], _ note: ShelfNote? = nil) {
        items = urls
        CutPill.shared.shelf(urls, note)
    }

    // MARK: Dragging out

    func drag(_ urls: [URL], from view: NSView, _ press: NSEvent) {
        dropMissing()
        leaving = urls.filter(items.contains)
        guard !leaving.isEmpty else { return }
        let p = view.convert(press.locationInWindow, from: nil)
        let all = leaving.enumerated().map { i, url -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let shift = CGFloat(min(i, 4) * 4)  // a small stack
            item.setDraggingFrame(NSRect(x: p.x - 16 + shift, y: p.y - 16 - shift, width: 32, height: 32),
                                  contents: NSWorkspace.shared.icon(forFile: url.path))
            return item
        }
        view.beginDraggingSession(with: all, event: press, source: self)
    }

    /// Everything Finder's own drags allow, so the place they land decides: same disk moves, another copies, ⌥ copies.
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        [.copy, .move, .link, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt p: NSPoint, operation: NSDragOperation) {
        let files = leaving
        leaving = []
        guard !operation.isEmpty else { return }  // nothing took them: they stay
        let byFinder = CGEvent(source: nil).flatMap { appUnder($0.location) }
            .flatMap(NSRunningApplication.init(processIdentifier:))?.bundleIdentifier == "com.apple.finder"
        follow(files, operation, byFinder: byFinder)
    }

    /// Takes files off the shelf once they have left, and says what became of them. Finder moves them a moment after it
    /// took them, many one by one. `late`: it hadn't moved these; they stay on the shelf, but it may still be asking.
    private func follow(_ files: [URL], _ answer: NSDragOperation, byFinder: Bool, late: Bool = false) {
        let copied = answer.contains(.copy), start = Date()
        var gone = 0, change = start
        leaveWatch?.invalidate()
        leaveWatch = every(late ? 0.5 : 0.05) { [weak self] look in
            let now = files.filter { !rcExists($0) }.count
            if now != gone { gone = now; change = Date() }
            let quiet = Date().timeIntervalSince(change) > (copied ? 0.3 : 1)
            if gone == files.count || quiet && (gone > 0 || !late) { self?.landing?() }
            else if late, Date().timeIntervalSince(start) > 120 { look.invalidate(); self?.landing = nil }
        }
        landing = { [weak self] in
            guard let self else { return }
            self.leaveWatch?.invalidate()
            self.landing = nil
            let stay = shelfStaying(files, answer: answer, byFinder: byFinder)
            // Late, only what is still on the shelf counts: the user may have taken it off meanwhile.
            let left = files.filter { !rcExists($0) && (!late || self.items.contains($0)) }.count
            shelfLog.notice("shelf: \(files.count) dragged out, answer \(answer.rawValue), \(left) left their folder, \(stay.count) stay, Finder \(byFinder)")
            if left > 0 || !late {
                self.set(self.items.filter { !files.contains($0) || stay.contains($0) },
                         shelfNote(dragged: files.count, gone: left, copied: copied, byFinder: byFinder))
            }
            if !stay.isEmpty { self.follow(stay, answer, byFinder: byFinder, late: true) }
        }
    }
}

/// The pill's window content, which takes the files dropped on it.
final class ShelfDropView: NSView {
    init(_ content: NSView) {
        super.init(frame: .zero)
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Never "move": the app the files come from might then delete its own.
    private func answer(_ drag: NSDraggingInfo) -> NSDragOperation {
        guard features.shelf, !Engine.shared.paused, drag.draggingSource as? Shelf == nil else { return [] }
        return [.generic, .copy, .link].first { drag.draggingSourceOperationMask.contains($0) } ?? []
    }
    override func draggingEntered(_ drag: NSDraggingInfo) -> NSDragOperation {
        let answer = answer(drag)
        CutPill.shared.over(!answer.isEmpty)
        return answer
    }
    override func draggingUpdated(_ drag: NSDraggingInfo) -> NSDragOperation { answer(drag) }
    override func draggingExited(_ drag: NSDraggingInfo?) { CutPill.shared.over(false) }
    override func draggingEnded(_ drag: NSDraggingInfo) { Shelf.shared.endDrag() }
    override func performDragOperation(_ drag: NSDraggingInfo) -> Bool {
        let urls = drag.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !urls.isEmpty { Shelf.shared.add(urls) }
        return !urls.isEmpty
    }
}

/// Lies over a card (or "Drag all"): a drag that starts here takes its files along.
struct DragOut: NSViewRepresentable {
    let urls: [URL]
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) { view.urls = urls }

    final class Handle: NSView {
        var urls: [URL] = []
        private var press: NSEvent?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with e: NSEvent) { press = e }
        override func mouseUp(with e: NSEvent) { press = nil }
        override func mouseDragged(with e: NSEvent) {
            guard let from = press, hypot(e.locationInWindow.x - from.locationInWindow.x, e.locationInWindow.y - from.locationInWindow.y) > 3 else { return }
            press = nil
            Shelf.shared.drag(urls, from: self, from)
        }
    }
}

/// The empty parts of the side bar and the floating pill: a drag moves it, a click does `click`. At the notch it stays put.
struct MoveHandle: NSViewRepresentable {
    var click: () -> Void = {}
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) { view.click = click }

    final class Handle: NSView {
        var click: () -> Void = {}
        private var press: NSPoint?, moved = false
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        // On the screen, not in the window, which moves along.
        override func mouseDown(with e: NSEvent) { press = NSEvent.mouseLocation; moved = false }
        override func mouseDragged(with e: NSEvent) {
            guard let press, ShelfPlace.current != .notch else { return }
            let now = NSEvent.mouseLocation, d = CGSize(width: now.x - press.x, height: now.y - press.y)
            if moved || hypot(d.width, d.height) > 3 { moved = true; CutPill.shared.dragged(to: d) }
        }
        override func mouseUp(with e: NSEvent) {
            press = nil
            if moved { CutPill.shared.dragEnded() } else { click() }
        }
    }
}

/// Finder › Shelf in the window.
struct ShelfPage: View {
    @ObservedObject private var shelf = Shelf.shared
    @AppStorage(Choice.shelfPlace.key) private var place = 0.0

    var body: some View {
        PageScaffold(page: .shelf,
                     summary: "Collect files from different folders, then drag them into any folder or app, like Mail or a website.",
                     tips: ["Start dragging files. A place to drop them opens at the top of the screen, or where you choose below.",
                            "Let go there. The files stay in their folder; the shelf only remembers them.",
                            "Go where you need them, and drag out one file or all of them. In Finder they move there; hold \u{2325} to copy.",
                            "The arrow makes the shelf small. To move files inside Finder only, Cut & Paste is quicker."]) {
            Section {
                FeatureCard(Prefs.shelf) { ShelfDemo(place: ShelfPlace(rawValue: Int(Choice.shelfPlace.valid(place))) ?? .notch) }
                HStack(spacing: 10) {
                    Image(systemName: shelf.items.isEmpty ? "tray" : "tray.full.fill")
                        .foregroundStyle(shelf.items.isEmpty ? Theme.quiet : Theme.green)
                    if shelf.items.isEmpty {
                        Text("The shelf is empty.").foregroundStyle(Theme.quiet)
                    } else {
                        let names = shelf.items.prefix(3).map(\.lastPathComponent).joined(separator: ", ")
                        Text("On the shelf: \(names)\(shelf.items.count > 3 ? " and \(shelf.items.count - 3) more" : "")")
                            .lineLimit(2).truncationMode(.middle)
                        Spacer()
                        Button("Empty Shelf") { shelf.remove(shelf.items) }
                    }
                }
                .padding(.vertical, 2)
            }
            Section {
                HStack(spacing: 8) {
                    ForEach(Choice.shelfPlace.options, id: \.value) { o in
                        let picked = Choice.shelfPlace.valid(place) == o.value
                        PictureTile(title: o.label, picked: picked, action: { Prefs.set(.shelfPlace, o.value) }) { PlacePicture(place: ShelfPlace(rawValue: Int(o.value)) ?? .notch) }
                    }
                }
                .padding(.vertical, 4)
                Text(note).font(.callout).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            } header: { Text("Where it opens") } footer: {
                Text("Dragging out works like a drag in Finder: on the same disk files move, so they leave the old folder. On another disk they are copied, and holding \u{2325} always copies. The shelf says which one it was. A file that macOS would soon delete, like a new screenshot dragged from its small preview, is saved on your Desktop first. Emptying the shelf, or quitting TouchSnap, never touches the files.")
                    .font(.callout).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            }
            ShelfLookSections()
        }
    }

    private var note: String {
        switch ShelfPlace(rawValue: Int(Choice.shelfPlace.valid(place))) {
        case .side: return "A bar at the edge of the screen. Drag it up, down or to the other side. Good if another app uses the notch. The \u{2318}X pill opens here too."
        case .floating: return "A pill you can put anywhere: drag it by an empty part, and it remembers the spot. Good if another app uses the notch. The \u{2318}X pill opens here too."
        default: return "Under the notch, or at the top of a screen without one. If another app uses the notch, choose one of the others. The \u{2318}X pill opens here too."
        }
    }
}

/// The look of the shelf, picked over a live one.
private struct ShelfLookSections: View {
    @AppStorage(Choice.shelfStyle.key) private var style = Choice.shelfStyle.standard
    @AppStorage(Choice.shelfColor.key) private var color = Choice.shelfColor.standard
    @Environment(\.accessibilityReduceTransparency) private var noGlass

    var body: some View {
        let style = Choice.shelfStyle.valid(style)
        Section {
            ShelfPreview()
            HStack(spacing: 8) {
                ForEach(Choice.shelfStyle.options, id: \.value) { o in
                    PictureTile(title: o.label, picked: style == o.value, action: { Prefs.set(.shelfStyle, o.value) }) {
                        Image(systemName: ["drop.fill", "circle.dotted", "circle.righthalf.filled", "circle.fill"][Int(o.value)]).font(.title2).frame(height: 26)
                    }
                }
            }
            .padding(.vertical, 4)
            if noGlass, style < 2 {
                Text("Reduce Transparency is on in macOS, so the shelf stays solid.").font(.callout).foregroundStyle(Theme.quiet)
            }
            if style < 2, Choice.shelfColor.valid(color) != ShelfLook.none { ChoiceRow(.shelfDark) } else if style == 0, !noGlass { ChoiceRow(.shelfCenter) }
            if style == 2 { ChoiceRow(.shelfDirection) }
        } header: { Text("How it looks") } footer: {
            Text("The \u{2318}X pill looks the same.").font(.callout).foregroundStyle(Theme.quiet)
        }
        Section(style == 2 ? "First color" : "Color") { ShelfColors(choice: .shelfColor, clear: style != 3, ownKey: Prefs.ownShelfKeys[0], own: Prefs.ownShelfColor) }
        if style == 2 { Section("Second color") { ShelfColors(choice: .shelfColor2, clear: true, ownKey: Prefs.ownShelfKeys[1], own: Prefs.ownShelfColor2) } }
        Section {
            HStack {
                RowText("Reset the look", "Puts the shelf back to black Liquid Glass.").accessibilityElement(children: .combine)
                Spacer()
                Button("Reset Look") { Prefs.resetShelfLook() }
            }
        }
    }
}

private struct ShelfColors: View {
    let choice: Choice
    let clear: Bool  // a solid shelf can't be: it is black then
    @AppStorage private var color: Double
    @AppStorage private var own: Int

    init(choice: Choice, clear: Bool, ownKey: String, own: Int) {
        self.choice = choice
        self.clear = clear
        _color = AppStorage(wrappedValue: choice.standard, choice.key)
        _own = AppStorage(wrappedValue: own, ownKey)
    }

    var body: some View {
        let mine = Double(RippleColor.own.rawValue), stored = choice.valid(color), picked = !clear && stored == ShelfLook.none ? ShelfLook.black : stored
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: clear ? 6 : 5), spacing: 12) {
            ForEach(choice.options.filter { $0.value != mine && (clear || $0.value != ShelfLook.none) }, id: \.value) { o in
                if o.value == ShelfLook.none {
                    Swatch(title: o.label, fill: AnyShapeStyle(.clear), picked: picked == o.value, help: "Clear, without a tint", check: .primary) { Prefs.set(choice, o.value) }
                        .overlay(alignment: .top) { if picked != o.value { Image(systemName: "line.diagonal").font(.system(size: 22, weight: .light)).foregroundStyle(Theme.quiet).frame(height: 42).allowsHitTesting(false) } }
                } else {
                    Swatch(title: o.label, fill: RippleColor(rawValue: Int(o.value)).map(swatchFill) ?? AnyShapeStyle(.black), picked: picked == o.value) { Prefs.set(choice, o.value) }
                }
            }
            OwnSwatch(hex: Binding(get: { own }, set: { own = $0; Prefs.set(choice, mine) }), picked: picked == mine) { Prefs.set(choice, mine) }
        }
        .padding(.vertical, 6)
    }
}

/// The real shelf with made-up files, over something colorful so the glass shows. Only to look at.
private struct ShelfPreview: View {
    @StateObject private var model: PillModel = {
        let m = PillModel()
        m.place = .floating
        for (name, type) in [("Invoice.pdf", UTType.pdf), ("Beach.jpg", .jpeg), ("Trip", .folder)] {
            let url = URL(fileURLWithPath: "/\(name)")
            m.shelf.append(url)
            m.previews[url] = NSWorkspace.shared.icon(for: type)
        }
        m.shelfOpen = true
        m.open = true
        return m
    }()

    var body: some View {
        CutPillView(model: model)
            .environment(\.colorScheme, .dark)
            .frame(height: 192)
            .background {
                LinearGradient(colors: [0xF0508C, 0x7C3AED, 0x2F8CF5].map { Color(nsColor: Theme.rgb($0)) }, startPoint: .leading, endPoint: .trailing)
                    .overlay { Circle().fill(Color(nsColor: Theme.rgb(0xF59A45))).frame(width: 130).offset(x: -150, y: 40) }
                    .overlay { Circle().fill(Color(nsColor: Theme.rgb(0xF4F9F6))).frame(width: 90).offset(x: 190, y: -50) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("How the shelf looks now")
            .padding(.vertical, 4)
    }
}

/// A small screen with the shelf in it.
private struct PlacePicture: View {
    let place: ShelfPlace
    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(lineWidth: 1.5).opacity(0.55)
            .overlay(alignment: place == .notch ? .top : place == .side ? .trailing : .bottom) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .frame(width: place == .side ? 8 : 24, height: place == .side ? 20 : 8)
                    .padding(place == .floating ? 6 : 0)
            }
            .frame(width: 62, height: 40)
    }
}
