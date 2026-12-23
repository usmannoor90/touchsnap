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
        case .tryIt: return "sparkles"
        case .keys: return "keyboard"
        case .cutPaste: return "scissors"
        case .rightClickMenu: return "contextualmenu.and.cursorarrow"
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
    @StateObject private var nav: Box<SettingsPage?>
    @StateObject private var setup = SetupState()
    @ObservedObject private var updater = Updater.shared
    /// nil: the page viewed last.
    init(page: SettingsPage?) {
        if let page { SettingsPage.last = page }  // onChange skips the first value
        _nav = StateObject(wrappedValue: Box(page ?? .last))
    }

    var body: some View {
        let page = nav.value ?? .tapping
        NavigationSplitView {
            List(selection: $nav.value) {
                ForEach(SettingsGroup.allCases, id: \.self) { group in
                    Section {
                        ForEach(group.pages) { row($0) }
                    } header: {
                        if !group.rawValue.isEmpty { Text(group.rawValue) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 200)
        } detail: {
            // Native grouped forms (like System Settings): the system draws the
            // sections, so they follow light/dark, accent color and Liquid Glass.
            Group {
                switch page {
                case .general: GeneralPage(setup: setup) { nav.value = .tryIt }
                case .tapping: TappingPage()
                case .dragging: DraggingPage()
                case .rightClick: RightClickGesturePage()
                case .tryIt: TryItPage()
                case .keys: KeysPage()
                case .cutPaste: CutPastePage()
                case .rightClickMenu: RightClickPage()
                case .about: AboutPage()
                }
            }
            .formStyle(.grouped)
            .navigationTitle(page.rawValue)
        }
        .onReceive(SetupState.tick) { _ in setup.refresh() }
        .onChange(of: nav.value) {
            guard let p = $0 else { nav.value = SettingsPage.last; return }  // ⌘-click deselects
            SettingsPage.last = p
            // The window is made in main.swift, so SwiftUI's title doesn't reach it.
            NSApp.windows.first { $0.identifier == SettingsPage.windowID }?.title = p.rawValue
        }
        .frame(minWidth: 780, minHeight: 560)
    }

    @ViewBuilder private func row(_ p: SettingsPage) -> some View {
        let left = setup.issues.count
        if p == .general, left > 0 {
            Label(p.rawValue, systemImage: p.symbol).tag(p)
                .badge(left)
                .accessibilityLabel("General, \(left) setup \(left == 1 ? "step" : "steps") left")
        } else if p == .about, case .available = updater.state {
            Label(p.rawValue, systemImage: p.symbol).tag(p)
                .badge("Update")
                .accessibilityLabel("\(p.rawValue), update available")
        } else {
            Label(p.rawValue, systemImage: p.symbol).tag(p)
        }
    }
}

/// Every page's frame: what the page is for, how to use it, then its settings.
struct PageScaffold<Content: View>: View {
    let page: SettingsPage
    let summary: String
    var tips: [String] = []
    @ViewBuilder let content: Content

    var body: some View {
        Form {
            Section {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: page.symbol)
                        .font(.system(size: 30)).foregroundStyle(Color.accentColor)
                        .frame(width: 44).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(page.rawValue).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text(summary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
            if !tips.isEmpty {
                Section("How to use it") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(tips.indices, id: \.self) { i in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(i + 1).").font(.body.monospacedDigit().bold()).foregroundStyle(Color.accentColor)
                                Text(tips[i]).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("How to use it. " + tips.enumerated().map { "Step \($0.offset + 1): \($0.element)" }.joined(separator: " "))
                }
            }
            content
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
        PageScaffold(page: .general,
                     summary: left == 0 ? "TouchSnap is set up. Check that it\u{2019}s working, pause it, or start it at login."
                                        : "\(left) of 3 setup steps left. Each one has a button that opens the right place in System Settings; this page updates by itself.",
                     tips: left > 0 ? [] : ["Pause stops TouchSnap\u{2019}s taps until you resume; the trackpad works the macOS way meanwhile.",
                                            "Leave Start at Login on, so tapping works right after you sign in."]) {
            if left > 0 { setupSection }
            statusSection
            if left == 0 { setupSection }
            if left == 0 && m.tapsWork && features.tapToClick {
                Section {
                    HStack {
                        Label("You\u{2019}re all set. Try your new taps on the practice board.", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Color.green)
                        Spacer()
                        Button("Open Try It", action: tryIt)
                    }
                }
            }
            resetSection
        }
        .onReceive(SetupState.tick) { _ in m.refresh() }
    }

    private var resetSection: some View {
        Section("Defaults") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Reset all settings")
                    Text("Puts every switch and choice back to how TouchSnap came. Start at Login and your right-click menu stay as they are.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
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
        Section("Setup") {
            ForEach(Array(SetupIssue.allCases.enumerated()), id: \.offset) { i, issue in
                step(i + 1, issue, done: !setup.issues.contains(issue))
            }
        }
    }

    private var statusSection: some View {
        Section("Status") {
            StatusRow(status: m.status) {
                Button(m.paused ? "Resume" : "Pause") {
                    Engine.shared.paused.toggle()
                    m.refresh()
                }
            }
            if Engine.shared.status == .unsupported { UpdateRow() }
            Toggle(isOn: Binding(get: { m.login }, set: { Prefs.setStartAtLogin($0); m.login = Prefs.startAtLogin })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start TouchSnap at login")
                    Text("Recommended, so tapping works right after you sign in.").font(.callout).foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .accessibilityHint("Recommended, so tapping works right after you sign in.")
            Toggle(isOn: Binding(get: { m.menuIcon }, set: { Prefs.setShowMenuIcon($0); m.menuIcon = $0 })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show TouchSnap in the menu bar")
                    Text("When it\u{2019}s off, TouchSnap keeps working. Open it again from Applications to get this window back.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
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
                .font(.title2).foregroundStyle(done ? Color.green : Color.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(done ? Color.secondary : Color.primary)
                if !done {
                    Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Step \(n): \(title). \(done ? "Done." : detail)")
            Spacer()
            if !done { Button(button) { SetupCheck.open(pane) } }
        }
        .padding(.vertical, 2)
    }
}

/// The status dot, title and detail, with a button after them.
struct StatusRow<Action: View>: View {
    let status: StatusInfo
    @ViewBuilder let action: Action

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(Color(nsColor: status.color)).frame(width: 12, height: 12).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.title).font(.headline)
                Text(status.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            action
        }
    }
}

/// A feature row: its live demo, explanation and on/off switch.
struct FeatureRow<Demo: View>: View {
    let toggle: Toggle_
    @ViewBuilder let demo: Demo
    @AppStorage private var on: Bool

    init(_ toggle: Toggle_, @ViewBuilder demo: () -> Demo) {
        self.toggle = toggle
        self.demo = demo()
        _on = AppStorage(wrappedValue: true, toggle.key)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            // The description says what the demo shows, so VoiceOver skips the demo.
            demo.opacity(on ? 1 : 0.4).accessibilityHidden(true)
            Toggle(isOn: Binding(get: { on }, set: { Prefs.set(toggle, $0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(toggle.title, systemImage: toggle.symbol).font(.headline)
                    Text(toggle.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            .accessibilityLabel(toggle.title)
            .accessibilityHint(toggle.detail)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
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
            VStack(alignment: .leading, spacing: 4) {
                Label(choice.title, systemImage: choice.symbol).font(.headline)
                Text(choice.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .pickerStyle(.menu)
        .accessibilityLabel(choice.title)
        .accessibilityHint(choice.detail)
        .padding(.vertical, 4)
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
                FeatureRow(Prefs.gestures[0]) { GestureDemo(kind: .tap) }
                FeatureRow(Prefs.gestures[1]) { GestureDemo(kind: .doubleTap) }
                FeatureRow(Prefs.system[1]) {
                    VStack(spacing: 4) {
                        Image(systemName: "timer").font(.system(size: 34)).foregroundStyle(Color.accentColor)
                        Text("0.5 s").font(.title3.bold())
                        Text("Windows default").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(width: 180)
                }
            }
            Section("Customize") {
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
                FeatureRow(Prefs.gestures[2]) {
                    VStack(spacing: 8) {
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
                FeatureRow(Prefs.gestures[3]) { GestureDemo(kind: .rightClick) }
            } footer: {
                Text("Scrolling, pinching and swiping stay exactly as macOS does them.")
            }
        }
    }
}

struct TryItPage: View {
    @StateObject private var log = Box<[(id: Int, symbol: String, text: String, fromTap: Bool)]>([])
    @StateObject private var counter = Box(0)
    @StateObject private var m = AppStatusModel()

    var body: some View {
        PageScaffold(page: .tryIt,
                     summary: "A practice board. Use your trackpad on it and TouchSnap shows what it understood.") {
            if !m.tapsWork { tapsOffSection }
            Section {
                Text("Tap anywhere \u{2022} double-tap \u{2022} two-finger tap \u{2022} tap-tap-drag the knight \u{2022} tap the knight, wait, then move the cursor: it must stay put.")
                    .foregroundStyle(.secondary)
                Playground { symbol, text, fromTap in
                    counter.value += 1
                    log.value.insert((counter.value, symbol, text, fromTap), at: 0)
                    if log.value.count > 6 { log.value.removeLast() }
                }
                .frame(height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Practice board")
            }
            Section("What TouchSnap saw") {
                if log.value.isEmpty {
                    Text(emptyText).foregroundStyle(.secondary)
                }
                ForEach(log.value, id: \.id) { e in
                    LabeledContent {
                        Text(e.fromTap ? "tap" : "physical press").foregroundStyle(e.fromTap ? Color.green : Color.secondary)
                    } label: {
                        Label(e.text, systemImage: e.symbol)
                    }
                }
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

/// A looping animation of fingers on a trackpad. Runs only while visible.
struct GestureDemo: View {
    enum Kind { case tap, doubleTap, tapDrag, safeMove, rightClick }
    let kind: Kind
    /// Reduce Motion: one still frame showing the result, instead of the loop.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Touch { let start, end: Double; let fingers: Int; let x0, x1: Double }
    private struct Script {
        let cycle: Double, touches: [Touch], effect: (at: Double, text: String), caption: String
        var item: Double? = nil  // x of the draggable item, if any
        var dragTouch: Int? = nil  // the touch that carries the item
    }

    private var script: Script {
        switch kind {
        case .tap:
            return Script(cycle: 2.2, touches: [Touch(start: 0.6, end: 0.72, fingers: 1, x0: 0.5, x1: 0.5)],
                          effect: (0.72, "Click"), caption: "Tap")
        case .doubleTap:
            return Script(cycle: 2.6, touches: [Touch(start: 0.5, end: 0.6, fingers: 1, x0: 0.5, x1: 0.5),
                                                Touch(start: 0.75, end: 0.85, fingers: 1, x0: 0.5, x1: 0.5)],
                          effect: (0.85, "Double-click"), caption: "Tap, tap")
        case .tapDrag:
            return Script(cycle: 3.4, touches: [Touch(start: 0.4, end: 0.5, fingers: 1, x0: 0.28, x1: 0.28),
                                                Touch(start: 0.6, end: 2.3, fingers: 1, x0: 0.28, x1: 0.72)],
                          effect: (2.3, "Dropped instantly"), caption: "Tap, then touch at once and slide",
                          item: 0.28, dragTouch: 1)
        case .safeMove:
            return Script(cycle: 3.4, touches: [Touch(start: 0.4, end: 0.5, fingers: 1, x0: 0.28, x1: 0.28),
                                                Touch(start: 1.1, end: 2.5, fingers: 1, x0: 0.28, x1: 0.72)],
                          effect: (1.4, "Cursor moves, nothing dragged"), caption: "Tap, pause, then move",
                          item: 0.28)
        case .rightClick:
            return Script(cycle: 2.2, touches: [Touch(start: 0.6, end: 0.72, fingers: 2, x0: 0.5, x1: 0.5)],
                          effect: (0.72, "Right-click menu"), caption: "Two-finger tap")
        }
    }

    var body: some View {
        let s = script
        VStack(spacing: 4) {
            Group {
                if reduceMotion {
                    Canvas { g, size in draw(s, s.effect.at, g, size) }
                } else {
                    TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
                        let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: s.cycle)
                        Canvas { g, size in draw(s, t, g, size) }
                    }
                }
            }
            .frame(width: 180, height: 104)
            Text(s.caption).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func progress(_ touch: Touch, _ t: Double) -> Double {
        // Fingers rest briefly before sliding, like a real drag.
        min(max((t - touch.start - 0.15) / max(touch.end - touch.start - 0.3, 0.01), 0), 1)
    }

    private func draw(_ s: Script, _ t: Double, _ g: GraphicsContext, _ size: CGSize) {
        let pad = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
        let padPath = Path(roundedRect: pad, cornerRadius: 12)
        g.fill(padPath, with: .color(.gray.opacity(0.12)))
        g.stroke(padPath, with: .color(.gray.opacity(0.35)), lineWidth: 1)
        let y = size.height * 0.64

        if let home = s.item {
            var x = home
            if let i = s.dragTouch {
                let d = s.touches[i]
                x = t < d.start ? d.x0 : t < d.end ? d.x0 + (d.x1 - d.x0) * progress(d, t) : d.x1
            }
            let rect = CGRect(x: size.width * x - 14, y: size.height * 0.2, width: 28, height: 22)
            g.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(.accentColor.opacity(0.85)))
            g.draw(Text("\u{265E}").font(.system(size: 15)).foregroundColor(.white), at: CGPoint(x: rect.midX, y: rect.midY))
        }

        for touch in s.touches {
            let spread = touch.fingers == 2 ? [-14.0, 14.0] : [0.0]
            if t >= touch.start && t < touch.end {
                let x = size.width * (touch.x0 + (touch.x1 - touch.x0) * progress(touch, t))
                for dx in spread {
                    let r = CGRect(x: x + dx - 10, y: y - 10, width: 20, height: 20)
                    g.fill(Path(ellipseIn: r), with: .color(.accentColor.opacity(0.9)))
                    g.stroke(Path(ellipseIn: r), with: .color(.white), lineWidth: 2)
                }
            } else if t >= touch.end && t < touch.end + 0.45 && touch.end - touch.start < 0.3 {
                let p = (t - touch.end) / 0.45
                let x = size.width * touch.x1
                for dx in spread {
                    let rad = 10 + 22 * p
                    let r = CGRect(x: x + dx - rad, y: y - rad, width: 2 * rad, height: 2 * rad)
                    g.stroke(Path(ellipseIn: r), with: .color(.accentColor.opacity(1 - p)), lineWidth: 2)
                }
            }
        }

        if t >= s.effect.at && t < s.effect.at + 0.9 {
            let a = 1 - max(0, (t - s.effect.at - 0.6) / 0.3)
            g.draw(Text(s.effect.text).font(.caption.bold()).foregroundColor(.primary.opacity(a)),
                   at: CGPoint(x: size.width / 2, y: 14))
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
                ((col + row) % 2 == 0 ? NSColor(srgbRed: 0.93, green: 0.85, blue: 0.71, alpha: 1)
                    : NSColor(srgbRed: 0.71, green: 0.53, blue: 0.39, alpha: 1)).setFill()
                NSRect(x: Double(col) * square, y: Double(row) * square, width: square, height: square).fill()
            }
        }
        let text = NSAttributedString(string: "\u{265E}", attributes: [.font: NSFont.systemFont(ofSize: 40),
                                                                   .foregroundColor: NSColor.black])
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
    }

    override func rightMouseDown(with e: NSEvent) {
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
                        Text("Version \(version) \u{00B7} free and open source (MIT)").foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                Text("TouchSnap makes your Mac trackpad tap like a Windows Precision Touchpad: instant clicks, double-taps that open folders, tap-tap-drag that drops the moment you lift, and two-finger right-click. Every timing was tuned on real touches, so tapping a chess piece and moving the cursor never drags it.")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("GitHub Page") { NSWorkspace.shared.open(URL(string: repoURL)!) }
                    Button("Report a Problem") { NSWorkspace.shared.open(URL(string: "\(repoURL)/issues/new")!) }
                    Button("Support TouchSnap \u{2615}") { NSWorkspace.shared.open(URL(string: "https://www.patreon.com/TouchSnap")!) }
                        .help("TouchSnap is free. A coffee on Patreon helps keep it updated.")
                }
            }

            Section("Updates") {
                UpdateRow()
                Toggle(isOn: $daily) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Check once a day")
                        Text("Asks GitHub for the newest version. A new one shows in TouchSnap\u{2019}s menu and sidebar; nothing installs by itself.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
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
