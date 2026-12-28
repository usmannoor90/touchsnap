import AppKit
import SwiftUI
import UniformTypeIdentifiers
import TapwiseCore

/// The settings file the Finder extension reads.
enum RCStore {
    private static var url: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(RCNames.settingsPath)
    }

    static func load() -> RCSettings {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(RCSettings.self, from: $0) } ?? .default
    }

    private static var alerting = false

    static func save(_ s: RCSettings) {
        do { try rcSaveSettings(s, to: url) } catch {
            // Later, not inside a SwiftUI update, and one at a time: typing saves on every key.
            guard !alerting else { return }
            alerting = true
            DispatchQueue.main.async {
                RightClickActions.alert("Couldn\u{2019}t save the right-click menu", "Your last change wasn\u{2019}t kept. \(error.localizedDescription)")
                alerting = false
            }
            return
        }
        DistributedNotificationCenter.default().postNotificationName(.init(RCNames.settingsChanged), object: nil, userInfo: nil, deliverImmediately: true)
    }
}

/// Apple's own on/off switch for the extension (System Settings > Login Items
/// & Extensions > Finder), driven with pluginkit.
enum RCExtension {
    private static func pluginkit(_ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return "" }
        p.waitUntilExit()
        return String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    }

    /// nil: macOS doesn't know the extension (Tapwise isn't in a real folder like /Applications).
    static var isOn: Bool? { rcPluginkitIsOn(pluginkit(["-m", "-i", RCNames.extensionID])) }

    static func set(_ on: Bool) { _ = pluginkit(["-e", on ? "use" : "ignore", "-i", RCNames.extensionID]) }
}

/// Editors and terminals offered under "Add to this menu" when installed.
private let suggestedApps = [
    "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "dev.zed.Zed", "com.sublimetext.4", "com.apple.dt.Xcode",
    "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "com.apple.TextEdit",
]

/// The Finder page: Finder keys, cut and paste, and the right-click menu. Click the folder, the file or empty space in a small
/// Finder window and edit the menu you get there.
struct RightClickPage: View {
    @StateObject private var settings = Box(RCStore.load())
    @StateObject private var registered = Box(true)
    /// Switched on here, but macOS left the extension off.
    @StateObject private var refused = Box(false)
    @StateObject private var place = Box(RCPlace.folder)
    @StateObject private var selected = Box<String?>(nil)
    @StateObject private var hovered = Box<String?>(nil)
    @StateObject private var note = Box<String?>(nil)
    @StateObject private var newType = Box("")
    @StateObject private var typeError = Box(false)
    @StateObject private var askReset = Box(false)
    /// What the user is typing in each file-types box, by item id (saved parsed, shown as typed).
    @StateObject private var typesText = Box([String: String]())

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private static let openCheck = RCOpenCheck()

    /// What the sample item is, for the open check: folder, or notes.txt.
    private var sampleKinds: [String] { place.value == .file ? ["txt"] : [RCOpenCheck.folder] }

    private static let help: [RCAction: String] = [
        .newFile: "Makes a new file where you right-clicked. Never replaces a file. Choose which kinds it offers:",
        .newFolder: "Makes an \u{201C}untitled folder\u{201D} where you right-clicked.",
        .copyPath: "Copies the full path. Hold \u{2325} (Option) while choosing it for a Windows-style path.",
        .copyName: "Copies the names of the selected items.",
        .cut: "Marks the selected items to move. Then right-click another folder and choose Paste Here.",
        .paste: "Moves the items you cut into this folder. Shows only after you cut something. Never replaces a file.",
        .hiddenFiles: "Shows hidden files (like .gitignore) in Finder, or hides them again, the same as pressing \u{2318}\u{21E7}. (Command-Shift-period).",
    ]

    var body: some View {
        PageScaffold(page: .rightClickMenu,
                     summary: "Choose what you get when you right-click in a Finder window or an upload window: New File, Copy Path, Open in your apps and more.",
                     tips: ["Click the folder, the file or the empty space in the sample window to see that menu.",
                            "Click an item for its options; \u{00D7} takes it off that menu.",
                            "Add your own apps from \u{201C}Add to this menu\u{201D}; pinned ones show on the main menu."]) {
            Section {
                Toggle(isOn: Binding(get: { settings.value.enabled }, set: setEnabled)) {
                    RowText("TouchSnap in Finder\u{2019}s right-click menu", "Adds handy items to the menu you get when you right-click in a Finder window on any drive, and in other apps\u{2019} upload and save windows.")
                }
                .greenSwitch()
                if !registered.value {
                    Text("macOS can\u{2019}t see TouchSnap\u{2019}s Finder extension yet. Move TouchSnap to the Applications folder and open it from there.")
                        .foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                } else if refused.value {
                    HStack {
                        Text("macOS didn\u{2019}t turn it on. Switch TouchSnap on under Finder in System Settings, then come back here.")
                            .foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Open System Settings", action: openExtensionSettings)
                    }
                }
            }

            Section {
                HStack(alignment: .top, spacing: 14) {
                    miniFinder
                    menuPreview
                }
                .padding(.vertical, 6)
                details
            } header: {
                Text("Your menu")
            } footer: {
                footerText("Click the folder, the file, or empty space to see the menu you get there. Click an item for its options; \u{00D7} takes it off that menu. Pin up to \(RCSettings.maxPinned) apps to the main menu; other apps go under \u{201C}Open in\u{201D}.")
            }
            .disabled(!settings.value.enabled)

            MenuIconSection(look: Binding(get: { settings.value.icons }, set: { v in update { $0.icons = v } }))
                .disabled(!settings.value.enabled)

            Section {
                HStack {
                    Button("Reset to Defaults\u{2026}") { askReset.value = true }
                    Spacer()
                    Button("Turn On in System Settings\u{2026}", action: openExtensionSettings)
                }
                .confirmationDialog("Reset the right-click menu to its defaults?", isPresented: $askReset.value) {
                    Button("Reset to Defaults", role: .destructive, action: reset)
                } message: {
                    Text("Your own New File types and icon look are deleted, and every item is back on the menu. Apps you added stay. You can\u{2019}t undo this.")
                }
            } footer: {
                footerText("Works in Finder windows on every drive, in other apps\u{2019} upload and save windows, and on the Desktop on recent macOS. If nothing shows, click Turn On in System Settings and switch TouchSnap on under Finder.")
            }
        }
        .onAppear(perform: syncWithSystem)
        // Back from System Settings: show what was switched there.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in syncWithSystem() }
        // "Choose App…" in Finder can add an app while this page is open: keep it current.
        .onReceive(DistributedNotificationCenter.default().publisher(for: .init(RCNames.settingsChanged))) { _ in
            settings.value = RCStore.load()
        }
    }

    // MARK: Mini Finder

    private var miniFinder: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0.opacity(0.75)).frame(width: 9, height: 9) }
                Spacer()
                Text("Documents").font(.caption).foregroundStyle(Theme.quiet).lineLimit(1).fixedSize()
                Spacer()
            }
            .padding(8)
            .background(Color.primary.opacity(0.05))
            HStack(alignment: .top, spacing: 10) {
                target(.folder, "Projects", NSWorkspace.shared.icon(for: .folder))
                target(.file, "notes.txt", NSWorkspace.shared.icon(for: .plainText))
                Spacer(minLength: 0)
            }
            .padding(14)
            Spacer(minLength: 0)
            Button { pick(.empty) } label: { Text("Empty space")
                .font(.caption).foregroundStyle(place.value == .empty ? Theme.green : Theme.quiet)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityAddTraits(place.value == .empty ? .isSelected : [])
        }
        .frame(width: 180, height: 230)
        .background(place.value == .empty ? Theme.green.opacity(0.12) : Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.15)))
        .contentShape(Rectangle())
        .onTapGesture { pick(.empty) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sample Finder window")
    }

    private func target(_ p: RCPlace, _ name: String, _ image: NSImage) -> some View {
        let on = place.value == p
        return Button { pick(p) } label: { VStack(spacing: 4) {
            Image(nsImage: image).resizable().frame(width: 46, height: 46)
                .padding(4)
                .background(on ? Color.primary.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
            Text(name).font(.caption)
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(on ? Theme.fill : .clear, in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(on ? Color.white : .primary)
        }
        .contentShape(Rectangle()) }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityLabel(p == .folder ? "A folder" : "A file")
    }

    // MARK: Menu preview

    private var menuPreview: some View {
        let kinds = sampleKinds
        let m = settings.value.menu(at: place.value) { Self.openCheck.canOpen($0, kinds: kinds) }
        return VStack(alignment: .leading, spacing: 1) {
            Text("Finder\u{2019}s own items\u{2026}").font(.callout).foregroundStyle(Theme.quiet)
                .padding(.horizontal, 8).padding(.vertical, 3)
            Divider().padding(.vertical, 3)
            if m.main.isEmpty && m.more.isEmpty {
                Text("Nothing from TouchSnap here yet.").foregroundStyle(Theme.quiet).padding(.horizontal, 8).padding(.vertical, 4)
            }
            ForEach(m.main, id: \.id) { item in
                menuRow(item, title: item.title, group: m.main.map(\.id), indent: false)
            }
            HStack(spacing: 8) {
                if let i = settings.value.icons.icon(RCAction.openIn.symbol, for: .openIn, dark: scheme == .dark) { Image(nsImage: i).frame(width: 18) }
                Text("Open in")
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.quiet)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(m.more.isEmpty ? .secondary : .primary)
            .help(m.more.isEmpty ? "Shows in Finder once it has an app" : "Apps that aren\u{2019}t pinned")
            ForEach(m.more) { app in
                menuRow(.app(app), title: app.name, group: m.more.map { "app:" + $0.id }, indent: true)
            }
            let shown = Set(m.main.map(\.id) + m.more.map { "app:" + $0.id })
            if settings.value.showChooseApp {
                HStack(spacing: 8) {
                    Text("Choose App\u{2026}")
                    Spacer()
                    Button { update { $0.showChooseApp = false } } label: { Image(systemName: "xmark") }
                        .buttonStyle(.borderless)
                        .help("Take Choose App off this menu").accessibilityLabel("Take Choose App off this menu")
                }
                .padding(.leading, 30).padding(.trailing, 8).padding(.vertical, 4)
                .help("Opens the item in any app you pick, and can add that app here")
            }
            addAppMenu(shown: shown)
            restoreMenu(shown: shown)
            if let n = note.value {
                Text(n).font(.caption).foregroundStyle(Theme.amber).padding(.horizontal, 8).padding(.bottom, 4)
            }
        }
        .padding(5)
        .frame(minWidth: 250, maxWidth: 340)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
    }

    private func menuRow(_ item: RCItem, title: String, group: [String], indent: Bool) -> some View {
        let isSel = selected.value == item.id
        let i = group.firstIndex(of: item.id) ?? 0
        // Quiet until pointed at or selected; always there for the keyboard and VoiceOver.
        let showTools = isSel || hovered.value == item.id || needsPlainControls
        return HStack(spacing: 8) {
            Button { withAnimation(motion) { selected.value = isSel ? nil : item.id } } label: {
                HStack(spacing: 8) {
                    icon(item)
                    Text(title).lineLimit(1)
                    if item == .action(.newFile) {
                        Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows its options").accessibilityAddTraits(isSel ? .isSelected : [])
            Spacer(minLength: 8)
            Group {
                if case .app(let app) = item {
                    Button { pin(app) } label: { Image(systemName: app.pinned ? "pin.fill" : "pin") }
                        .help(app.pinned ? "Move under \u{201C}Open in\u{201D}" : "Pin to the main menu")
                        .accessibilityLabel(app.pinned ? "Move \(app.name) under Open in" : "Pin \(app.name) to the main menu")
                }
                Button { swap(group, i, i - 1) } label: { Image(systemName: "chevron.up") }
                    .disabled(i == 0).help("Move up").accessibilityLabel("Move up")
                Button { swap(group, i, i + 1) } label: { Image(systemName: "chevron.down") }
                    .disabled(i == group.count - 1).help("Move down").accessibilityLabel("Move down")
                Button { hide(item.id) } label: { Image(systemName: "xmark") }
                    .help("Take off this menu").accessibilityLabel("Take \(title) off this menu")
            }
            .frame(minWidth: 20, minHeight: 22).opacity(showTools ? 1 : 0)
            .animation(.easeOut(duration: 0.12), value: showTools)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(isSel ? Color.white : .primary)
        .padding(.leading, indent ? 30 : 8).padding(.trailing, 8).padding(.vertical, 4)
        .background(isSel ? Theme.fill : .clear, in: RoundedRectangle(cornerRadius: 5))
        .contentShape(Rectangle())
        .onHover { hovered.value = $0 ? item.id : hovered.value == item.id ? nil : hovered.value }
        .onTapGesture { withAnimation(motion) { selected.value = isSel ? nil : item.id } }
    }

    @ViewBuilder private func icon(_ item: RCItem) -> some View {
        switch item {
        case .action(let a): if let i = settings.value.icons.icon(a.symbol, for: a, dark: scheme == .dark) { Image(nsImage: i).resizable().frame(width: 18, height: 18) }
        case .app(let app): if settings.value.icons.style != .none { Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 18, height: 18) }
        }
    }

    /// The last row of the Open in group: put an app in this menu.
    private func addAppMenu(shown: Set<String>) -> some View {
        let apps = settings.value.apps.filter { !shown.contains("app:" + $0.id) }
        let added = Set(settings.value.apps.map(\.path))
        let kinds = sampleKinds
        let probe = { (url: URL) in
            Self.openCheck.canOpen(RCApp(id: "", name: "", path: url.path, rule: .default(for: .openIn), pinned: false), kinds: kinds)
        }
        // Apps that say they open this kind first (Finder itself left out), then the usual editors and terminals.
        let type = place.value == .file ? UTType.plainText : .folder
        var capable = RCOpenCheck.withoutCopies(NSWorkspace.shared.urlsForApplications(toOpen: type))
        capable += suggestedApps.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.filter(probe)
        var seen = added
        capable = capable.filter { $0.lastPathComponent != "Finder.app" && seen.insert($0.path).inserted }
        let found = suggestedApps.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            .filter { seen.insert($0.path).inserted }
        return Menu {
            if !apps.isEmpty {
                Section("Your apps") {
                    ForEach(apps) { app in
                        Button { show("app:" + app.id); selected.value = "app:" + app.id } label: {
                            Label { Text(app.name) } icon: { Image(nsImage: Self.smallIcon(app.path)) }
                        }
                    }
                }
            }
            if !capable.isEmpty {
                Section(place.value == .file ? "Can open notes.txt" : "Can open a folder") {
                    ForEach(capable.prefix(10), id: \.self) { url in
                        Button { addApp(url) } label: {
                            Label { Text(appName(url)) } icon: { Image(nsImage: Self.smallIcon(url.path)) }
                        }
                    }
                }
            }
            if !found.isEmpty {
                Section("Other editors and terminals") {
                    ForEach(found, id: \.self) { url in
                        Button { addApp(url) } label: {
                            Label { Text(appName(url)) } icon: { Image(nsImage: Self.smallIcon(url.path)) }
                        }
                    }
                }
            }
            Divider()
            Button("Other App\u{2026}") { chooseApp() }
        } label: {
            Label("Add an app\u{2026}", systemImage: "plus")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.leading, 30).padding(.vertical, 3)
        .help("Add an app to \u{201C}Open in\u{201D}")
    }

    /// Built-in items taken off this menu; shown only when there are some.
    @ViewBuilder private func restoreMenu(shown: Set<String>) -> some View {
        let p = place.value
        let gone = RCAction.builtIns.filter { $0.allowedPlaces.contains(p) && !shown.contains($0.rawValue) }
        let chooseGone = !settings.value.showChooseApp
        if !gone.isEmpty || chooseGone {
            Divider().padding(.vertical, 3)
            Menu {
                ForEach(gone, id: \.self) { a in
                    Button { show(a.rawValue) } label: { Label(a.title, systemImage: a.symbol) }
                }
                if chooseGone {
                    Button { update { $0.showChooseApp = true } } label: { Label("Choose App\u{2026}", systemImage: "app.badge") }
                }
            } label: {
                Label("Restore a removed item", systemImage: "arrow.uturn.backward")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 3)
        }
    }

    private static func smallIcon(_ path: String) -> NSImage {
        let i = NSWorkspace.shared.icon(forFile: path)
        i.size = NSSize(width: 16, height: 16)
        return i
    }

    // MARK: Details of the selected item

    @ViewBuilder private var details: some View {
        if let id = selected.value, let item = settings.value.item(id), let rule = settings.value.rule(id) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    icon(item)
                    Text(item.title).fontWeight(.semibold)
                }
                if case .action(let a) = item, let h = Self.help[a] {
                    Text(h).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                }
                if item == .action(.newFile) { newFileKinds }
                if place.value == .file {
                    HStack {
                        Text("Show for")
                        TextField("File types", text: Binding(
                            get: { typesText.value[id] ?? rule.fileTypes.joined(separator: ", ") },
                            set: { text in
                                typesText.value[id] = text
                                update { $0.update(id) { $0.fileTypes = rcParseExtensions(text) } }
                            }), prompt: Text("All files"))
                            .labelsHidden().textFieldStyle(.roundedBorder).frame(maxWidth: 220)
                    }
                    Text("Leave empty for every file, or list types like png, jpg.").font(.caption).foregroundStyle(Theme.quiet)
                }
                if case .app(let app) = item {
                    if app.smart, place.value != .file || rule.fileTypes.isEmpty, !Self.openCheck.canOpen(app, kinds: sampleKinds) {
                        Text("\(app.name) is added. It can\u{2019}t open \(place.value == .file ? "notes.txt" : "a folder"), so it isn\u{2019}t on the menu above. In Finder it shows on the files it can open.")
                            .foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                    }
                    Toggle("On the main menu, not under \u{201C}Open in\u{201D}", isOn: Binding(get: { app.pinned }, set: { _ in pin(app) }))
                        .toggleStyle(.checkbox)
                    Toggle("Only where it can open the item", isOn: Binding(
                        get: { app.smart },
                        set: { v in update { s in if let i = s.apps.firstIndex(where: { $0.id == app.id }) { s.apps[i].smart = v } } }))
                        .toggleStyle(.checkbox)
                        .help("Uses what macOS knows about the app. Terminals always show on folders.")
                    Text(FileManager.default.fileExists(atPath: app.path) ? app.path : "Not found: \(app.path)")
                        .font(.caption).foregroundStyle(Theme.quiet).textSelection(.enabled)
                    Button("Remove \(app.name) from TouchSnap") {
                        update { $0.removeApp(app.id) }
                        selected.value = nil
                    }
                }
            }
            .padding(.vertical, 4)
        } else {
            Text("Click an item in the menu to see its options.").foregroundStyle(Theme.quiet)
        }
    }

    private var newFileKinds: some View {
        VStack(alignment: .leading, spacing: 8) {
            customTypes
            ForEach(RCFileGroup.allCases, id: \.self) { g in
                VStack(alignment: .leading, spacing: 4) {
                    Text(g.title).font(.subheadline).foregroundStyle(Theme.quiet)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), alignment: .leading, spacing: 4) {
                        ForEach(g.types, id: \.self) { t in
                            Toggle(isOn: Binding(get: { !settings.value.hiddenFileTypes.contains(t) },
                                                 set: { on in update { if on { $0.hiddenFileTypes.remove(t) } else { $0.hiddenFileTypes.insert(t) } } })) {
                                Label(t.title, systemImage: t.symbol)
                            }
                            .toggleStyle(.checkbox)
                        }
                    }
                }
            }
        }
    }

    /// The user's own New File types: chips to remove, a box to add.
    private var customTypes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your types").font(.subheadline).foregroundStyle(Theme.quiet)
            if !settings.value.customFileTypes.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 4), alignment: .leading, spacing: 6) {
                    ForEach(settings.value.customFileTypes, id: \.self) { e in
                        HStack(spacing: 4) {
                            Text("." + e).font(.callout.monospaced())
                            Button { update { $0.removeCustomType(e) } } label: { Image(systemName: "xmark.circle.fill") }
                                .buttonStyle(.borderless).foregroundStyle(Theme.quiet)
                                .help("Remove .\(e)").accessibilityLabel("Remove .\(e)")
                        }
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                    }
                }
            }
            HStack {
                TextField("New type", text: Binding(get: { newType.value }, set: { newType.value = $0; typeError.value = false }),
                          prompt: Text("yaml"))
                    .labelsHidden().textFieldStyle(.roundedBorder).frame(maxWidth: 140)
                    .onSubmit(addType)
                Button("Add", action: addType).disabled(newType.value.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if typeError.value {
                Text("Type one extension, like yaml or json. Letters and numbers only, not one New File already has.")
                    .font(.caption).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
            }
            Divider().padding(.vertical, 2)
        }
    }

    private func addType() {
        var ok = false
        update { ok = $0.addCustomType(newType.value) }
        typeError.value = !ok
        if ok { newType.value = "" }
    }

    // MARK: Changes

    private func footerText(_ s: String) -> some View {
        Text(s).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var motion: Animation { Theme.motion(reduced: reduceMotion) }

    private func update(_ change: (inout RCSettings) -> Void) {
        // Rows slide to their new place.
        withAnimation(motion) { change(&settings.value) }
        RCStore.save(settings.value)
    }

    private func pick(_ p: RCPlace) {
        place.value = p
        selected.value = nil
        note.value = nil
    }

    private func swap(_ group: [String], _ a: Int, _ b: Int) {
        guard group.indices.contains(a), group.indices.contains(b) else { return }
        update { s in
            guard let x = s.order.firstIndex(of: group[a]), let y = s.order.firstIndex(of: group[b]) else { return }
            s.order.swapAt(x, y)
        }
    }

    private func pin(_ app: RCApp) {
        var ok = true
        update { ok = $0.setPinned(app.id, !app.pinned) }
        note.value = ok ? nil : "You can pin up to \(RCSettings.maxPinned) apps. Unpin one first."
    }

    private func hide(_ id: String) {
        update { $0.hide(id, at: place.value) }
        if selected.value == id { selected.value = nil }
        note.value = nil
    }

    private func show(_ id: String) {
        update { $0.show(id, at: place.value) }
        note.value = nil
    }

    private func appName(_ url: URL) -> String {
        (FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension
    }

    private func addApp(_ url: URL) {
        var id = ""
        update { id = $0.rememberApp(name: appName(url), path: url.path) }
        selected.value = "app:" + id  // its options also show when it isn't on the sample's menu
        note.value = nil
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        panel.message = "Choose an app for \u{201C}Open in\u{201D} in Finder\u{2019}s right-click menu."
        if panel.runModal() == .OK, let url = panel.url { addApp(url) }
    }

    /// Back to the default items; added apps stay, keeping their pins.
    private func reset() {
        update { s in
            let apps = s.apps.map { app -> RCApp in var a = app; a.rule = .default(for: .openIn); return a }
            let enabled = s.enabled
            s = .default
            s.enabled = enabled
            s.apps = apps
            s.order += apps.map { "app:" + $0.id }
        }
        UserDefaults.standard.removeObject(forKey: MenuIconSection.ownKey)
        typesText.value = [:]
        selected.value = nil
        note.value = nil
    }

    private func setEnabled(_ on: Bool) {
        RCExtension.set(on)
        let now = RCExtension.isOn
        registered.value = now != nil
        refused.value = on && now == false
        update { $0.enabled = now ?? on }
    }

    private func openExtensionSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
    }

    /// The user may have switched the extension in System Settings: show that.
    private func syncWithSystem() {
        let before = settings.value.enabled
        DispatchQueue.global(qos: .userInitiated).async {  // asking takes a moment, and the page shouldn't wait
            let now = RCExtension.isOn
            DispatchQueue.main.async {
                guard settings.value.enabled == before else { return }  // switched here meanwhile: this answer is old
                registered.value = now != nil
                guard let on = now else { return }
                if on { refused.value = false }
                if on != before { update { $0.enabled = on } }
            }
        }
    }
}

/// Return and Delete in Finder, Windows-style.
struct KeysPage: View {
    var body: some View {
        PageScaffold(page: .keys,
                     summary: "Two Windows habits for Finder: Return opens the selected item, and Delete goes back to the previous folder.",
                     tips: ["Select a file or folder and press Return to open it.",
                            "Press Delete to go back, like the back button.",
                            "Renaming, the search box and \u{2318}Delete (Move to Trash) work as usual."]) {
            Section {
                FeatureCard(Prefs.system[0]) { FinderKeysDemo() }
            }
        }
    }
}

/// Moving files with \u{2318}X and \u{2318}V.
struct CutPastePage: View {
    var body: some View {
        PageScaffold(page: .cutPaste,
                     summary: "Move files the Windows way: cut them, then paste them in another folder. After \u{2318}V, \u{2318}Z undoes the move.",
                     tips: ["Select files in Finder and press \u{2318}X (or right-click \u{2192} Cut). They get a scissors badge and stay put for now.",
                            "Open another folder and press \u{2318}V (or right-click \u{2192} Paste Here) to move them there.",
                            "Changed your mind? Press Esc in Finder, or the \u{00D7} on the cut pill."]) {
            CutSection()
        }
    }
}

/// Cut and Paste: the keys, the pill, and what is cut right now.
struct CutSection: View {
    @ObservedObject private var board = CutBoard.shared

    var body: some View {
        Section {
            FeatureCard(Prefs.cut[0]) { FinderKeysDemo(kind: .cutPaste) }
            FeatureRow(Prefs.cut[1])
            FeatureRow(Prefs.cut[2])
            HStack(spacing: 10) {
                Image(systemName: board.items.isEmpty ? "scissors" : "scissors.circle.fill")
                    .foregroundStyle(board.items.isEmpty ? Theme.quiet : Theme.amber)
                if board.items.isEmpty {
                    Text("Nothing is cut right now.").foregroundStyle(Theme.quiet)
                } else {
                    let names = board.items.prefix(3).map(\.lastPathComponent).joined(separator: ", ")
                    Text("Cut: \(names)\(board.items.count > 3 ? " and \(board.items.count - 3) more" : "")")
                        .lineLimit(2).truncationMode(.middle)
                    Spacer()
                    Button("Cancel Cut") { board.clear() }
                }
            }
            .padding(.vertical, 2)
        } footer: {
            Text("Nothing is ever replaced without Finder asking you first. The \u{00D7} on one file in the pill leaves just that file where it is.")
                .font(.callout).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }
}
