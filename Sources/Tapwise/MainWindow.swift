import AppKit
import SwiftUI
import TapwiseCore

// No @State in this file: the Command Line Tools lack SwiftUI's macro plugin,
// so view state lives in small ObservableObjects instead.
final class Box<T>: ObservableObject {
    @Published var value: T
    init(_ value: T) { self.value = value }
}


extension SettingsPage: Identifiable {
    public var id: String { rawValue }
    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .tapping: return "hand.tap"
        case .dragging: return "hand.draw"
        case .rightClick: return "cursorarrow.click.2"
        case .ripple: return "circle.circle"
        case .tryIt: return "sparkles"
        case .keys: return "keyboard"
        case .cutPaste: return "scissors"
        case .shelf: return "tray"
        case .rightClickMenu: return "contextualmenu.and.cursorarrow"
        case .goToPath: return "character.cursor.ibeam"  // as in Finder's toolbar
        case .appearance: return "drop"
        case .about: return "questionmark.circle"
        }
    }
    static let windowID = NSUserInterfaceItemIdentifier("settings")
    /// The page viewed last, so the window reopens where you left it.
    static var last: SettingsPage {
        get { SettingsPage(stored: UserDefaults.standard.string(forKey: "settingsPage"), setupDone: SetupCheck.allGood) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "settingsPage") }
    }
}

/// The setup problems right now, checked once a second while the window is open.
final class SetupState: ObservableObject {
    @Published var issues = SetupState.current()
    // Static: a parent redraw makes new views, and a per-view timer would restart before it fires.
    static let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    static func current() -> [SetupIssue] {
        setupIssues(granted: SetupCheck.accessibilityGranted,
                    macTapToClickOn: SetupCheck.macTapToClickOn, macDraggingOn: SetupCheck.macDraggingOn)
    }
    func refresh() { let now = Self.current(); if now != issues { issues = now } }
}

struct RootView: View {
    @StateObject private var nav: Box<SettingsPage>
    @StateObject private var setup = SetupState()
    @ObservedObject private var updater = Updater.shared
    private let look = LookStyle(.window, plain: Theme.page)
    /// nil: the page viewed last.
    init(page: SettingsPage?) {
        if let page { SettingsPage.last = page }  // onChange skips the first value
        _nav = StateObject(wrappedValue: Box(page ?? .last))
    }

    var body: some View {
        let page = nav.value
        // Not a NavigationSplitView: it puts its list on a glass panel of its own, and glass on glass goes grey.
        HStack(spacing: WindowWords.gap) {
            // A moment later: the list sets this while SwiftUI is still drawing, which macOS warns about. nil: ⌘-click deselects.
            List(selection: Binding<SettingsPage?>(get: { nav.value }, set: { p in DispatchQueue.main.async { nav.value = p ?? nav.value } })) {
                ForEach(SettingsGroup.allCases, id: \.self) { group in
                    Section {
                        ForEach(group.pages) { p in
                            // The tag goes outside: a badge hides one inside, and the page couldn't be opened.
                            // Our own highlight: macOS's follows the Mac's accent color.
                            row(p).tag(p).listRowBackground(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(p == page ? Theme.picked : .clear).moves(with: page).padding(.horizontal, 10))
                        }
                    } header: {
                        if !group.rawValue.isEmpty { Text(group.rawValue).foregroundStyle(Theme.quiet) }
                    }
                }
            }
            .background(NoSystemHighlight())
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .frame(width: WindowWords.list)
            // Native grouped forms (like System Settings): the system draws the
            // sections, so they follow light/dark, accent color and Liquid Glass.
            ZStack { Group {
                switch page {
                case .general: GeneralPage(setup: setup) { nav.value = .tryIt }
                case .tapping: TappingPage()
                case .dragging: DraggingPage()
                case .rightClick: RightClickGesturePage()
                case .ripple: RipplePage()
                case .tryIt: TryItPage()
                case .keys: KeysPage()
                case .cutPaste: CutPastePage()
                case .shelf: ShelfPage()
                case .rightClickMenu: RightClickPage()
                case .goToPath: GoToPathPage { nav.value = .rightClickMenu }
                case .appearance: AppearancePage()
                case .about: AboutPage()
                }
            }.id(page).transition(.arrive) }.moves(with: page)
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity)
        }
        .padding([.horizontal, .bottom], WindowWords.rim).padding(.top, WindowWords.top)
        .clipShape(WindowWords())  // a page scrolls inside its panel
        .ignoresSafeArea()
        // Nothing is behind the words of clear glass: it is right around them.
        .shadow(color: look.plain.opacity(look.clear ? 0.9 : 0), radius: 1.5).shadow(color: look.plain.opacity(look.clear ? 0.9 : 0), radius: 5)
        .background { WindowWords().stroke(.primary.opacity(look.glass ? 0 : 0.1)).ignoresSafeArea() }  // where a page ends; Apple's glass stays as it is
        .background { LookGlass(look: look, shape: RoundedRectangle(cornerRadius: 16, style: .continuous)).ignoresSafeArea() }
        .background { SeeThrough(dark: look.dark) }
        .tint(.primary)  // green is for switches that are on, not for every menu
        .onReceive(SetupState.tick) { _ in setup.refresh() }
        .onChange(of: nav.value) { p in
            SettingsPage.last = p
            // The window is made in main.swift, so SwiftUI's title doesn't reach it.
            NSApp.windows.first { $0.identifier == SettingsPage.windowID }?.title = p.rawValue
        }
        .frame(minWidth: 820, minHeight: 580)
    }

    @ViewBuilder private func row(_ p: SettingsPage) -> some View {
        let left = setup.issues.count
        if p == .general, left > 0 {
            label(p)
                .badge(left)
                .accessibilityLabel("General, \(left) setup \(left == 1 ? "step" : "steps") left")
        } else if p == .about, case .available = updater.state {
            label(p)
                .badge("Update")
                .accessibilityLabel("\(p.rawValue), update available")
        } else {
            label(p)
        }
    }

    private func label(_ p: SettingsPage) -> some View {
        // Fixed colors: macOS would turn a selected row's text white. Fixed weight: it could leave the last page's name bold.
        Label { Text(p.rawValue).fontWeight(p == nav.value ? .semibold : .regular).foregroundStyle(Color(nsColor: .labelColor)) } icon: {
            Image(systemName: p.symbol).foregroundStyle(p == nav.value ? Theme.green : Theme.quiet)
        }
    }
}

/// Switches off macOS's own row highlight in the list it sits behind; the rows draw ours.
private struct NoSystemHighlight: NSViewRepresentable {
    final class Finder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in
                var v = self?.superview
                while let here = v {
                    if let table = Self.table(in: here) { table.selectionHighlightStyle = .none; return }
                    v = here.superview
                }
            }
        }
        private static func table(in v: NSView) -> NSTableView? {
            (v as? NSTableView) ?? v.subviews.lazy.compactMap { table(in: $0) }.first
        }
    }
    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) {}
}

/// The parts of the window with words on them, the list and the page. Each scrolls inside its own.
private struct WindowWords: Shape {
    static let rim = 20.0, top = 36.0  // the window's buttons sit on the clear strip on top
    static let list = 196.0, gap = 18.0
    func path(in r: CGRect) -> Path {
        let y = r.minY + Self.top, h = r.height - Self.top - Self.rim, x = r.minX + Self.rim, page = x + Self.list + Self.gap
        return Path { p in
            for panel in [CGRect(x: x, y: y, width: Self.list, height: h), CGRect(x: page, y: y, width: r.maxX - Self.rim - page, height: h)] {
                p.addPath(RoundedRectangle(cornerRadius: 18, style: .continuous).path(in: panel))
            }
        }
    }
}

/// Lets the desktop show through the window, and gives it light words on a dark color.
private struct SeeThrough: NSViewRepresentable {
    let dark: Bool
    final class Hook: NSView {
        var dark = false { didSet { apply() } }
        override func viewDidMoveToWindow() { apply() }
        private func apply() {
            window?.titlebarAppearsTransparent = true  // or it draws a grey strip over the sidebar
            window?.isOpaque = false
            window?.backgroundColor = .clear
            window?.appearance = dark ? NSAppearance(named: .darkAqua) : nil
        }
    }
    func makeNSView(context: Context) -> Hook { Hook() }
    func updateNSView(_ view: Hook, context: Context) { view.dark = dark }
}

/// Every page's frame: its title, what it is for, then its settings.
struct PageScaffold<Content: View>: View {
    let page: SettingsPage
    let summary: String
    var tips: [String] = []
    @ViewBuilder let content: Content

    var body: some View {
        PageForm {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(page.rawValue).font(.system(size: 34, weight: .semibold)).tracking(-1.2).foregroundStyle(.primary).accessibilityAddTraits(.isHeader)
                    Text(summary).font(.system(size: 14)).lineSpacing(2).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !tips.isEmpty { TipsButton(tips: tips) }
            }
        } content: { content }
    }
}

/// A grouped form with something drawn straight on the page above its cards.
struct PageForm<Header: View, Content: View>: View {
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content

    var body: some View {
        Form {
            Section {} header: { header.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 2) }
            content
        }
        .glassButtons()
    }
}

/// The "?" by a page's title: how to use what is on the page, step by step.
struct TipsButton: View {
    let tips: [String]
    @StateObject private var open = Box(false)

    var body: some View {
        Button { open.value.toggle() } label: { Label("How to use it", systemImage: "questionmark.circle") }
            .fixedSize()
            .popover(isPresented: $open.value, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("How to use it").font(.headline)
                    ForEach(tips.indices, id: \.self) { i in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(i + 1)").font(.body.monospacedDigit().bold()).foregroundStyle(Theme.green)
                            Text(tips[i]).fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(16).frame(width: 320, alignment: .leading)
            }
    }
}

// MARK: General

/// TouchSnap's state for the General page, refreshed once a second while it's open.
final class AppStatusModel: ObservableObject {
    @Published var status = StatusInfo.current
    @Published var login = Prefs.startAtLogin
    @Published var menuIcon = Prefs.showMenuIcon
    @Published var paused = Engine.shared.paused
    @Published var tapsWork = StatusInfo.tapsWork
    /// Goes up with each gesture, for the ring on the status card.
    @Published var gestures = 0
    /// Its kind, for the shape of the ripple.
    @Published var kind = GestureKind.click
    private var lastAgo = Engine.shared.lastGesture?.secondsAgo ?? .infinity
    /// Often, so the ring follows the tap; the rest of the page needs no more than a second.
    static let tapTick = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
    func watchTaps() {
        guard let (last, ago) = Engine.shared.lastGesture else { return }
        if ago < lastAgo { kind = last; gestures += 1; status = StatusInfo.current }
        lastAgo = ago
    }
    func refresh() {
        status = StatusInfo.current
        login = Prefs.startAtLogin
        menuIcon = Prefs.showMenuIcon
        paused = Engine.shared.paused
        tapsWork = StatusInfo.tapsWork
    }
}

/// Setup, status, pause and login on one page. While setup is unfinished its
/// steps come first; once done, the status leads and the steps sit below as ticks.
struct GeneralPage: View {
    @ObservedObject var setup: SetupState
    @StateObject private var m = AppStatusModel()
    @StateObject private var askReset = Box(false)
    let tryIt: () -> Void

    var body: some View {
        let left = setup.issues.count
        PageForm {
            StatusHero(status: m.status, on: m.tapsWork && left == 0, paused: m.paused, pulse: m.gestures, kind: m.kind) {
                Engine.shared.paused.toggle()
                m.refresh()
            }
        } content: {
            if left > 0 { setupSection }
            settingsSection
            if left == 0 {
                Section {
                    DisclosureGroup {
                        setupSteps
                    } label: {
                        Label { Text("Setup complete").fontWeight(.medium) } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                        }
                    }
                    if m.tapsWork && features.tapToClick {
                        HStack {
                            RowText("Try your new taps", "A practice board that names every gesture it sees.")
                            Spacer()
                            Button("Open Try It", action: tryIt)
                        }
                    }
                }
            }
            resetSection
        }
        .onReceive(SetupState.tick) { _ in m.refresh() }
        .onReceive(AppStatusModel.tapTick) { _ in m.watchTaps() }
    }

    private var resetSection: some View {
        Section {
            HStack {
                RowText("Reset all settings", "Puts every switch and choice back to how TouchSnap came. Start at Login and your right-click menu stay as they are.")
                    .accessibilityElement(children: .combine)
                Spacer()
                Button("Reset to Defaults\u{2026}") { askReset.value = true }
            }
            .confirmationDialog("Reset all settings to their defaults?", isPresented: $askReset.value) {
                Button("Reset to Defaults", role: .destructive) { Prefs.resetAll() }
            } message: {
                Text("Switches you turned off come back on. You can\u{2019}t undo this.")
            }
        }
    }

    private var setupSection: some View {
        let left = setup.issues.count
        return Section { setupSteps } header: { Text("Setup").font(.headline).foregroundStyle(.primary) } footer: {
            Text("\(left) of 3 steps left. Each button opens the right place in System Settings, and this page updates by itself.")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var setupSteps: some View {
        ForEach(Array(SetupIssue.allCases.enumerated()), id: \.offset) { i, issue in
            step(i + 1, issue, done: !setup.issues.contains(issue))
        }
    }

    private var settingsSection: some View {
        Section {
            if Engine.shared.status == .unsupported { UpdateRow() }
            Toggle(isOn: Binding(get: { m.login }, set: { Prefs.setStartAtLogin($0); m.login = Prefs.startAtLogin })) {
                RowText("Start TouchSnap at login", "Recommended, so tapping works right after you sign in.")
            }
            .greenSwitch()
            .accessibilityHint("Recommended, so tapping works right after you sign in.")
            Toggle(isOn: Binding(get: { m.menuIcon }, set: { Prefs.setShowMenuIcon($0); m.menuIcon = $0 })) {
                RowText("Show TouchSnap in the menu bar", "When it\u{2019}s off, TouchSnap keeps working. Open it again from Applications to get this window back.")
            }
            .greenSwitch()
            .accessibilityHint("When it\u{2019}s off, TouchSnap keeps working. Open it again from Applications to get this window back.")
        }
    }

    private func step(_ n: Int, _ issue: SetupIssue, done: Bool) -> some View {
        let (title, detail, button, pane): (String, String, String, String) = {
            switch issue {
            case .accessibility:
                return ("Allow TouchSnap in \(SetupCheck.permissionName)",
                        "TouchSnap needs it to send clicks. Already switched on? That entry is from an older copy: remove it with \u{2212}, then add TouchSnap again.",
                        "Open Settings", SetupCheck.accessibilityPane)
            case .macTapToClick:
                return ("Turn off macOS \u{201C}Tap to click\u{201D}",
                        "Otherwise every tap clicks twice. Trackpad \u{203A} Point & Click.", "Open Trackpad", SetupCheck.trackpadPane)
            case .macDragging:
                return ("Turn off \u{201C}Use trackpad for dragging\u{201D}",
                        "It delays every tap. Accessibility \u{203A} Pointer Control \u{203A} Trackpad Options.",
                        "Open Pointer Control", SetupCheck.pointerControlPane)
            }
        }()
        return HStack(alignment: .center, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(n).circle")
                .font(.title2).foregroundStyle(done ? Theme.green : Theme.amber)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium).foregroundStyle(done ? Theme.quiet : Color.primary)
                if !done {
                    Text(detail).font(.callout).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Step \(n): \(title). \(done ? "Done." : detail)")
            Spacer()
            if !done {
                // Only the first step left is the main button.
                if setup.issues.first == issue { Button(button) { SetupCheck.open(pane) }.mainButton() }
                else { Button(button) { SetupCheck.open(pane) } }
            }
        }
        .padding(.vertical, 2)
    }
}

/// The top of General: is TouchSnap working? A glass panel over dark water that lights up green with each tap.
struct StatusHero: View {
    let status: StatusInfo
    let on: Bool, paused: Bool, pulse: Int, kind: GestureKind
    let toggle: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: paused ? "hand.raised.slash" : StatusInfo.needsAttention ? "exclamationmark" : "hand.tap")
                .font(.system(size: 26, weight: .medium)).foregroundStyle(Theme.text).morphingSymbol()
                .frame(width: 84, height: 58).silverPad(12).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Image(systemName: StatusInfo.symbol).foregroundStyle(on ? Theme.mint : paused ? .white : Theme.pending)
                        .morphingSymbol().accessibilityHidden(true)
                    Text(status.title).font(.system(size: 20, weight: .semibold)).tracking(-0.4).fixedSize(horizontal: false, vertical: true)
                }
                Text(status.detail).font(.body).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            // Not a glass button: glass can't sit on glass.
            Button(action: toggle) {
                Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill").morphingSymbol()
                    .font(.body.weight(.medium)).foregroundStyle(Theme.text)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(.white, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(PressStyle())
        }
        .foregroundStyle(.white)
        .padding(16)
        .glassPanel(RoundedRectangle(cornerRadius: 18))
        .environment(\.colorScheme, .dark)  // light text: the backdrop is dark in both modes
        .padding(EdgeInsets(top: 34, leading: 18, bottom: 18, trailing: 18))
        .background { TapBackdrop(pulse: pulse, kind: kind).saturation(on ? 1 : 0.35) }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, -10)  // as wide as the cards below
        .animation(Theme.motion(reduced: reduceMotion), value: on)
        .animation(Theme.motion(reduced: reduceMotion), value: paused)
    }
}

/// The status dot, title and detail, with a button after them.
struct StatusRow<Action: View>: View {
    let status: StatusInfo
    @ViewBuilder let action: Action

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: StatusInfo.symbol).font(.title3).foregroundStyle(Color(nsColor: status.color)).accessibilityHidden(true)
            RowText(status.title, status.detail).accessibilityElement(children: .combine)
            Spacer()
            action
        }
    }
}

/// A feature's switch and explanation.
struct FeatureRow: View {
    let toggle: Toggle_
    @AppStorage private var on: Bool

    init(_ toggle: Toggle_) {
        self.toggle = toggle
        _on = AppStorage(wrappedValue: true, toggle.key)
    }

    var body: some View {
        Toggle(isOn: Binding(get: { on }, set: { Prefs.set(toggle, $0) })) { RowText(toggle.title, toggle.detail) }
            .greenSwitch()
            .accessibilityLabel(toggle.title)
            .accessibilityHint(toggle.detail)
    }
}

/// A feature with its live demo on top.
struct FeatureCard<Demo: View>: View {
    let toggle: Toggle_
    @ViewBuilder let demo: Demo
    @AppStorage private var on: Bool

    init(_ toggle: Toggle_, @ViewBuilder demo: () -> Demo) {
        self.toggle = toggle
        self.demo = demo()
        _on = AppStorage(wrappedValue: true, toggle.key)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // The description says what the demo shows, so VoiceOver skips the demo.
            demo.saturation(on ? 1 : 0).opacity(on ? 1 : 0.4).accessibilityHidden(true)
                .moves(with: on)
            FeatureRow(toggle)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(.vertical, 4)
    }
}

/// A choice row: what it does and a pop-up menu.
struct ChoiceRow: View {
    let choice: Choice
    @AppStorage private var value: Double

    init(_ choice: Choice) {
        self.choice = choice
        _value = AppStorage(wrappedValue: choice.standard, choice.key)
    }

    var body: some View {
        Picker(selection: Binding(get: { choice.valid(value) }, set: { Prefs.set(choice, $0) })) {
            ForEach(choice.options, id: \.value) { Text($0.label).tag($0.value) }
        } label: {
            RowText(choice.title, choice.detail)
        }
        .pickerStyle(.menu)
        .accessibilityLabel(choice.title)
        .accessibilityHint(choice.detail)
    }
}

// MARK: Trackpad

struct TappingPage: View {
    var body: some View {
        PageScaffold(page: .tapping,
                     summary: "A light touch clicks right away, like a Windows touchpad. No pressing down, no waiting.",
                     tips: ["Tap once with one finger to click.",
                            "Tap twice quickly in the same spot to open a folder; three times to select a line.",
                            "Pressing the trackpad down still clicks as usual."]) {
            Section {
                HStack(alignment: .top, spacing: 20) {
                    FeatureCard(Prefs.gestures[0]) { GestureDemo(kind: .tap) }
                    FeatureCard(Prefs.gestures[1]) { GestureDemo(kind: .doubleTap) }
                }
            }
            Section("Customize") {
                FeatureRow(Prefs.system[1])
                ChoiceRow(.doubleTap)
                ChoiceRow(.typing)
            }
        }
    }
}

struct DraggingPage: View {
    var body: some View {
        PageScaffold(page: .dragging,
                     summary: "Tap, then touch again and slide to drag. It drops the moment you lift, and a tap followed by moving the cursor never drags by accident.",
                     tips: ["Tap once, then put your finger straight back down.",
                            "Slide to move the item; lift to drop it.",
                            "Just moving the cursor after a tap is safe: nothing gets dragged."]) {
            Section {
                FeatureCard(Prefs.gestures[2]) {
                    HStack(spacing: 20) {
                        GestureDemo(kind: .tapDrag)
                        GestureDemo(kind: .safeMove)
                    }
                }
            }
            Section("Customize") {
                ChoiceRow(.keepDragKey)
                ChoiceRow(.dragTiming)
            }
        }
    }
}

struct RightClickGesturePage: View {
    var body: some View {
        PageScaffold(page: .rightClick,
                     summary: "Tap with two fingers to right-click, anywhere on the Mac.",
                     tips: ["Rest two fingers lightly on the trackpad and lift them together.",
                            "The menu opens where the cursor is.",
                            "To change what Finder\u{2019}s menu shows, open Right-Click Menu under Finder."]) {
            Section {
                FeatureCard(Prefs.gestures[3]) { GestureDemo(kind: .rightClick) }
            } footer: {
                Text("Scrolling, pinching and swiping stay exactly as macOS does them.")
            }
        }
    }
}

struct TryItPage: View {
    @StateObject private var log = Box<[(id: Int, symbol: String, text: String, fromTap: Bool)]>([])
    @StateObject private var counter = Box(0)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var m = AppStatusModel()

    var body: some View {
        PageScaffold(page: .tryIt,
                     summary: "A practice board. Use your trackpad on it and TouchSnap shows what it understood.") {
            if !m.tapsWork { tapsOffSection }
            Section {
                HStack(alignment: .top, spacing: 16) {
                    Playground { symbol, text, fromTap in
                        counter.value += 1
                        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
                        withAnimation(Theme.motion(reduced: reduceMotion)) {
                            log.value.insert((counter.value, symbol, text, fromTap), at: 0)
                            if log.value.count > 6 { log.value.removeLast() }
                        }
                    }
                    .frame(width: 352, height: 308)  // 8 by 7 squares
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("Practice board")
                    VStack(alignment: .leading, spacing: 12) {
                        Text("What TouchSnap saw").font(.headline)
                        if log.value.isEmpty {
                            Text(emptyText).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(log.value, id: \.id) { e in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: e.symbol).foregroundStyle(Theme.green).frame(width: 18).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(e.text).fixedSize(horizontal: false, vertical: true)
                                    Text(e.fromTap ? "tap" : "physical press").font(.caption)
                                        .foregroundStyle(e.fromTap ? Theme.green : Theme.quiet)
                                }
                            }
                            .accessibilityElement(children: .combine)
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .padding(.vertical, 4)
            } footer: {
                Text("Try a tap, a double-tap, a two-finger tap, and tap-tap-drag on the knight. Then tap the knight, wait, and move the cursor: it must stay put.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onReceive(SetupState.tick) { _ in m.refresh() }
    }

    private var emptyText: String {
        if !m.tapsWork { return "Nothing yet. Taps are off right now; see the top of this page." }
        return features.tapToClick ? "Nothing yet. Give the board a tap." : "Nothing yet. Tap to click is off; turn it on in Tapping."
    }

    /// Why taps do nothing on the board, with the button that fixes it when there is one.
    private var tapsOffSection: some View {
        Section {
            StatusRow(status: m.status) {
                if m.paused {
                    Button("Resume") { Engine.shared.paused = false; m.refresh() }
                } else if Engine.shared.status == .needsAccessibility {
                    Button("Open Settings") { SetupCheck.open(SetupCheck.accessibilityPane) }
                }
            }
        }
    }
}

/// A small chess board that reports clicks, double-clicks, right-clicks and
/// drags, and whether they came from a Tapwise tap or a physical press.
struct Playground: NSViewRepresentable {
    let report: (String, String, Bool) -> Void
    func makeNSView(context: Context) -> PlaygroundView { PlaygroundView(report: report) }
    func updateNSView(_ view: PlaygroundView, context: Context) { view.report = report }
}

final class PlaygroundView: NSView {
    var report: (String, String, Bool) -> Void
    private var knight = CGPoint(x: 66, y: 110)  // centre of a square
    private var grab: CGPoint?
    private var moved = false
    private let square = 44.0

    init(report: @escaping (String, String, Bool) -> Void) {
        self.report = report
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        for col in 0..<Int(bounds.width / square) + 1 {
            for row in 0..<Int(bounds.height / square) + 1 {
                Theme.rgb((col + row) % 2 == 0 ? 0xEEF3F8 : 0x5A93CC).setFill()
                NSRect(x: Double(col) * square, y: Double(row) * square, width: square, height: square).fill()
            }
        }
        let text = NSAttributedString(string: "\u{265E}", attributes: [.font: NSFont.systemFont(ofSize: moved ? 46 : 40),
                                                                   .foregroundColor: Theme.rgb(0x101214)])
        let size = text.size()
        text.draw(at: CGPoint(x: knight.x - size.width / 2, y: knight.y - size.height / 2))
    }

    private func fromTap(_ e: NSEvent) -> Bool { e.cgEvent.map(Engine.isTapwiseEvent) ?? false }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        let names = [1: ("cursorarrow.click", "Click"), 2: ("cursorarrow.click.2", "Double-click"),
                     3: ("text.alignleft", "Triple-click")]
        let n = names[min(e.clickCount, 3)] ?? names[1]!
        report(n.0, n.1, fromTap(e))
        ring(at: p)
        grab = hypot(p.x - knight.x, p.y - knight.y) < 26 ? CGPoint(x: p.x - knight.x, y: p.y - knight.y) : nil
        moved = false
    }

    override func mouseDragged(with e: NSEvent) {
        guard let grab else { return }
        let p = convert(e.locationInWindow, from: nil)
        if !moved { report("hand.draw", "Dragging the knight", fromTap(e)) }
        moved = true
        knight = CGPoint(x: min(max(p.x - grab.x, 20), bounds.width - 20), y: min(max(p.y - grab.y, 20), bounds.height - 20))
        needsDisplay = true
    }

    override func mouseUp(with e: NSEvent) {
        if moved {
            // Snap to the square, like a real move.
            knight = CGPoint(x: (floor(knight.x / square) + 0.5) * square, y: (floor(knight.y / square) + 0.5) * square)
            needsDisplay = true
            report("checkmark.circle", "Dropped the moment you lifted", fromTap(e))
        }
        grab = nil
        moved = false
        needsDisplay = true
    }

    /// A ring spreads from the spot that was clicked.
    private func ring(at p: CGPoint) {
        wantsLayer = true
        let r = CAShapeLayer()
        r.path = CGPath(ellipseIn: CGRect(x: -30, y: -30, width: 60, height: 60), transform: nil)
        r.position = p
        r.fillColor = nil
        r.strokeColor = Theme.rgb(0x101214).cgColor
        r.lineWidth = 4
        r.opacity = 0
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.9; fade.toValue = 0
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 0.2; grow.toValue = 1
        let both = CAAnimationGroup()
        // Reduce Motion: the ring only fades.
        both.animations = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? [fade] : [fade, grow]
        both.duration = 0.45
        both.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer?.addSublayer(r)
        CATransaction.begin()
        CATransaction.setCompletionBlock { r.removeFromSuperlayer() }
        r.add(both, forKey: nil)
        CATransaction.commit()
    }

    override func rightMouseDown(with e: NSEvent) {
        ring(at: convert(e.locationInWindow, from: nil))
        report("contextualmenu.and.cursorarrow", "Right-click", fromTap(e))
        let menu = NSMenu()
        menu.addItem(withTitle: "Right-click works", action: nil, keyEquivalent: "")
        NSMenu.popUpContextMenu(menu, with: e, for: self)
    }
}

// MARK: TouchSnap

struct AboutPage: View {
    @AppStorage(Updater.dailyKey) private var daily = true
    @StateObject private var diagnostics = Box(Engine.shared.diagnostics())
    @StateObject private var backupNote = Box<String?>(nil)

    private func saveBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.propertyList]
        panel.nameFieldStringValue = "TouchSnap Settings"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Prefs.backup(menu: RCStore.load()).write(to: url, options: .atomic)
            backupNote.value = "Saved as \u{201C}\(url.lastPathComponent)\u{201D}."
        } catch { RightClickActions.alert("Couldn\u{2019}t save your settings", error.localizedDescription) }
    }

    private func restoreBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.propertyList]
        panel.prompt = "Restore"
        panel.message = "Choose a file you saved with TouchSnap. It replaces the settings you have now."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let menu = try Prefs.restore(Data(contentsOf: url))
            if menu.enabled { RCExtension.set(true) }  // macOS has its own switch for it, off on a new Mac
            RCStore.save(menu)
            Prefs.loadEverywhere()
            backupNote.value = "Your settings are back."
        } catch { RightClickActions.alert("Couldn\u{2019}t restore your settings", "\u{201C}\(url.lastPathComponent)\u{201D} isn\u{2019}t a settings file from TouchSnap. Nothing was changed.") }
    }

    var body: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        PageScaffold(page: .about,
                     summary: "Your version and updates, where to get help, and the details to include in a bug report.",
                     tips: ["Check for Updates downloads and installs the newest version for you.",
                            "Something wrong? Click Copy Diagnostics.",
                            "Then click Report a Problem and paste them into the report."]) {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TouchSnap").font(.title3.bold())
                        Text("Version \(version) \u{00B7} free and open source (MIT)").foregroundStyle(Theme.quiet)
                    }
                }
                .accessibilityElement(children: .combine)
                Text("TouchSnap makes your Mac trackpad tap like a Windows Precision Touchpad: instant clicks, double-taps that open folders, tap-tap-drag that drops the moment you lift, and two-finger right-click. Every timing was tuned on real touches, so tapping a chess piece and moving the cursor never drags it.")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Website") { NSWorkspace.shared.open(URL(string: "https://usmannoor90.github.io/touchsnap/")!) }
                    Button("GitHub") { NSWorkspace.shared.open(URL(string: repoURL)!) }
                    Button("Report a Problem") { NSWorkspace.shared.open(URL(string: "\(repoURL)/issues/new")!) }
                    Button("Support TouchSnap \u{2615}") { NSWorkspace.shared.open(URL(string: "https://www.patreon.com/TouchSnap")!) }
                        .help("TouchSnap is free. A coffee on Patreon helps keep it updated.")
                }
            }

            Section("Updates") {
                HStack(alignment: .top) {
                    UpdateRow()
                    Spacer()
                    Button("What\u{2019}s New") { NSWorkspace.shared.open(URL(string: "\(repoURL)/releases")!) }
                }
                Toggle(isOn: $daily) {
                    RowText("Check once a day", "Asks GitHub for the newest version. A new one shows in TouchSnap\u{2019}s menu and sidebar; nothing installs by itself.")
                }
                .greenSwitch()
            }

            Section("Settings backup") {
                HStack {
                    RowText("Take your settings to another Mac", backupNote.value ?? "One file with every switch, your looks and your right-click menu. Start at Login isn\u{2019}t in it.")
                        .accessibilityElement(children: .combine)
                    Spacer()
                    Button("Save\u{2026}") { saveBackup() }
                    Button("Restore\u{2026}") { restoreBackup() }
                }
            }

            // Permission, devices and settings at a glance, for bug reports.
            Section("Diagnostics") {
                ForEach(diagnostics.value.indices, id: \.self) { i in
                    LabeledContent(diagnostics.value[i].0) { Text(diagnostics.value[i].1).textSelection(.enabled) }
                }
                HStack {
                    Button("Refresh") { diagnostics.value = Engine.shared.diagnostics() }
                    Button("Copy Diagnostics") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(diagnostics.value.map { "\($0.0): \($0.1)" }.joined(separator: "\n"), forType: .string)
                    }
                }
            }
        }
    }
}
