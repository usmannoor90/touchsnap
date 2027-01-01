// Finder right-click menu: settings, requests, naming and path rules.
import AppKit
import Foundation
import Testing
@testable import Tapwise
@testable import TapwiseCore

/// Stands in for the app's own menu.
private final class Handler: NSObject, RCMenuHandler {
    func newFile(_ s: AnyObject?) {}; func newFolder(_ s: AnyObject?) {}; func copyPath(_ s: AnyObject?) {}
    func copyName(_ s: AnyObject?) {}; func cut(_ s: AnyObject?) {}; func paste(_ s: AnyObject?) {}
    func hiddenFiles(_ s: AnyObject?) {}; func openIn(_ s: AnyObject?) {}; func chooseApp(_ s: AnyObject?) {}
}

@Suite struct RightClickTests {
    private func ids(_ s: RCSettings, _ place: RCPlace, _ ext: [String] = []) -> [String] {
        s.items(at: place, extensions: ext).map(\.id)
    }

    private func on() -> RCSettings { var s = RCSettings.default; s.enabled = true; return s }

    @Test func desktopItemsAreNotShownInAWindow() {
        #expect(!rcRevealInWindow(URL(fileURLWithPath: "/Users/a/Desktop"), home: "/Users/a"))
        #expect(!rcRevealInWindow(URL(fileURLWithPath: "/Users/a/Desktop/"), home: "/Users/a"))
        #expect(rcRevealInWindow(URL(fileURLWithPath: "/Users/a/Desktop/Folder"), home: "/Users/a"))
        #expect(rcRevealInWindow(URL(fileURLWithPath: "/Users/a/Documents"), home: "/Users/a"))
    }

    @Test func defaultsAreOffWithAllActions() {
        var s = RCSettings.default
        #expect(s.enabled == false)
        #expect(s.items(at: .empty).isEmpty, "main switch off hides everything")
        s.enabled = true
        #expect(ids(s, .empty) == ["newFile", "newFolder", "paste", "copyPath", "hiddenFiles"])
        #expect(ids(s, .folder) == ["newFile", "newFolder", "cut", "paste", "copyPath", "copyName"])
        #expect(ids(s, .file, ["txt"]) == ["cut", "copyPath", "copyName"])
        #expect(!RCAction.builtIns.contains(.openIn), "Open in is per app, not a built-in row")
    }

    @Test func placesOnlyWhereTheActionMakesSense() {
        #expect(RCAction.copyName.allowedPlaces == [.folder, .file])
        #expect(RCAction.newFile.allowedPlaces == [.empty, .folder])
        var s = on()
        s.rules[.copyName]!.places.insert(.empty)  // not allowed: ignored
        #expect(!ids(s, .empty).contains("copyName"))
    }

    @Test func actionSwitchedOffOrUntickedPlaceIsHidden() {
        var s = on()
        s.rules[.copyName]!.on = false
        s.rules[.copyPath]!.places.remove(.empty)
        #expect(!ids(s, .file, ["md"]).contains("copyName"))
        #expect(!ids(s, .empty).contains("copyPath"))
        #expect(ids(s, .folder).contains("copyPath"))
    }

    @Test func fileTypesFilterFiles() {
        var s = on()
        s.rules[.copyName]!.fileTypes = ["png", "JPG"]
        #expect(ids(s, .file, ["png"]).contains("copyName"))
        #expect(ids(s, .file, ["jpg", "PNG"]).contains("copyName"), "case-insensitive")
        #expect(!ids(s, .file, ["png", "txt"]).contains("copyName"), "every file must match")
        #expect(!ids(s, .file, [""]).contains("copyName"), "no extension does not match a list")
        #expect(ids(s, .folder).contains("copyName"), "folders ignore the file-type list")
    }

    @Test func fileTypesParsedFromText() {
        #expect(rcParseExtensions(" .png, jpg  heic;PNG ") == ["png", "jpg", "heic"])
        #expect(rcParseExtensions("   ") == [])
    }

    @Test func orderIsFollowed() {
        var s = on()
        s.order = ["copyPath", "newFolder", "newFile", "copyName"]
        #expect(ids(s, .empty) == ["copyPath", "newFolder", "newFile"])
    }

    @Test func newFileTypesCanBeHidden() {
        var s = RCSettings.default
        #expect(s.newFileTypes(in: .code) == [.html, .css, .js, .py, .swift, .sh])
        s.hiddenFileTypes = [.css, .swift]
        #expect(s.newFileTypes(in: .code) == [.html, .js, .py, .sh])
        #expect(s.newFileTypes(in: .text) == [.txt, .rtf, .md])
    }

    @Test func addedAppShowsEverywhereAfterBuiltIns() {
        var s = on()
        let id = s.addApp(name: "Visual Studio Code", path: "/Applications/Visual Studio Code.app")
        #expect(ids(s, .empty) == ["newFile", "newFolder", "paste", "copyPath", "hiddenFiles", "app:" + id])
        #expect(ids(s, .folder).last == "app:" + id)
        #expect(ids(s, .file, ["py"]).last == "app:" + id)
        #expect(s.items(at: .empty).last?.title == "Open in Visual Studio Code")
    }

    @Test func appRuleFiltersLikeBuiltIns() {
        var s = on()
        let id = s.addApp(name: "Code", path: "/Applications/Code.app")
        s.update("app:" + id) { $0.fileTypes = ["py", "swift"]; $0.places.remove(.empty) }
        #expect(ids(s, .file, ["py"]).contains("app:" + id))
        #expect(!ids(s, .file, ["txt"]).contains("app:" + id))
        #expect(!ids(s, .empty).contains("app:" + id))
        s.update("app:" + id) { $0.on = false }
        #expect(!ids(s, .folder).contains("app:" + id))
    }

    @Test func removeAppDropsItEverywhere() {
        var s = on()
        let a = s.addApp(name: "Terminal", path: "/System/Applications/Utilities/Terminal.app")
        let b = s.addApp(name: "Warp", path: "/Applications/Warp.app")
        s.removeApp(a)
        #expect(s.apps.map(\.id) == [b])
        #expect(!s.order.contains("app:" + a))
        #expect(ids(s, .folder).last == "app:" + b)
    }

    @Test func openPlanUsesOnlyKnownApps() {
        var s = on()
        let id = s.addApp(name: "Terminal", path: "/System/Applications/Utilities/Terminal.app")
        let folder = RCRequest(action: .openIn, target: "/Users/me/proj", items: [], option: id)
        let plan = try! #require(rcOpenPlan(folder, s))
        #expect(plan.app.path == "/System/Applications/Utilities/Terminal.app")
        #expect(plan.urls.map(\.path) == ["/Users/me/proj"], "no selection: the window's folder")
        let files = RCRequest(action: .openIn, target: "/Users/me/proj", items: ["/Users/me/proj/a.py", "/Users/me/proj/b.py"], option: id)
        #expect(rcOpenPlan(files, s)?.urls.map(\.lastPathComponent) == ["a.py", "b.py"])
        #expect(rcOpenPlan(RCRequest(action: .openIn, target: "/", items: [], option: "not-added"), s) == nil, "unknown id: nothing opens")
        #expect(rcOpenPlan(RCRequest(action: .openIn, target: "/", items: [], option: nil), s) == nil)
        #expect(rcOpenPlan(RCRequest(action: .newFile, target: "/", items: [], option: id), s) == nil)
    }

    @Test func firstTwoAppsArePinnedRestGoUnderOpenIn() {
        var s = on()
        let a = s.addApp(name: "Code", path: "/A/Code.app")
        let b = s.addApp(name: "Terminal", path: "/A/Terminal.app")
        let c = s.addApp(name: "iTerm", path: "/A/iTerm.app")
        #expect(s.apps.map(\.pinned) == [true, true, false])
        let m = s.menu(at: .folder)
        #expect(m.main.map(\.id) == ["newFile", "newFolder", "cut", "paste", "copyPath", "copyName", "app:" + a, "app:" + b])
        #expect(m.more.map(\.id) == [c])
    }

    @Test func atMostThreeAppsPinned() {
        var s = on()
        let ids = (0..<4).map { s.addApp(name: "App\($0)", path: "/A/\($0).app") }
        let third = s.setPinned(ids[2], true)
        let fourth = s.setPinned(ids[3], true)
        #expect(third && !fourth, "fourth pin refused")
        #expect(s.pinnedCount == 3)
        let unpin = s.setPinned(ids[0], false), again = s.setPinned(ids[3], true)
        #expect(unpin && again)
    }

    @Test func hideRemovesFromOnePlaceOnly() {
        var s = on()
        s.hide("copyName", at: .file)
        #expect(!ids(s, .file, ["txt"]).contains("copyName"))
        #expect(ids(s, .folder).contains("copyName"))
        s.show("copyName", at: .file)
        #expect(ids(s, .file, ["txt"]).contains("copyName"))
    }

    @Test func appHiddenEverywhereIsDeleted() {
        var s = on()
        let a = s.addApp(name: "Code", path: "/A/Code.app")
        s.hide("app:" + a, at: .empty)
        s.hide("app:" + a, at: .folder)
        #expect(s.apps.count == 1)
        s.hide("app:" + a, at: .file)
        #expect(s.apps.isEmpty && !s.order.contains("app:" + a))
    }

    @Test func appWithoutPinnedKeyDecodesUnpinned() throws {
        let json = #"{"enabled":true,"apps":[{"id":"x","name":"Code","path":"/A/Code.app","rule":{"on":true,"places":["folder"],"fileTypes":[]}}]}"#
        let s = try JSONDecoder().decode(RCSettings.self, from: Data(json.utf8))
        #expect(s.apps.first?.pinned == false)
        #expect(s.order.last == "app:x")
    }

    @Test func smartAppsShowOnlyWhereTheyCanOpen() {
        var s = on()
        let a = s.addApp(name: "TextEdit", path: "/A/TextEdit.app")
        let no: (RCApp) -> Bool = { _ in false }
        #expect(s.apps[0].smart, "on by default")
        #expect(!s.items(at: .folder, canOpen: no).map(\.id).contains("app:" + a))
        #expect(s.items(at: .folder).map(\.id).contains("app:" + a), "no check given: shown")
        s.apps[0].smart = false
        #expect(s.items(at: .folder, canOpen: no).map(\.id).contains("app:" + a), "switch off: always shown")
    }

    @Test func typedFileTypesWinOverTheCheck() {
        var s = on()
        let a = s.addApp(name: "Code", path: "/A/Code.app")
        s.update("app:" + a) { $0.fileTypes = ["log"] }
        let no: (RCApp) -> Bool = { _ in false }
        #expect(s.items(at: .file, extensions: ["log"], canOpen: no).map(\.id).contains("app:" + a))
        #expect(!s.items(at: .folder, canOpen: no).map(\.id).contains("app:" + a), "folders still checked")
    }

    @Test func appWithoutSmartKeyDecodesSmart() throws {
        let json = #"{"apps":[{"id":"x","name":"Code","path":"/A/Code.app","rule":{"on":true,"places":["folder"],"fileTypes":[]}}]}"#
        #expect(try JSONDecoder().decode(RCSettings.self, from: Data(json.utf8)).apps.first?.smart == true)
    }

    @Test func openCheckAsksMacOS() {
        let check = RCOpenCheck()
        let textEdit = RCApp(id: "t", name: "TextEdit", path: "/System/Applications/TextEdit.app", rule: .default(for: .openIn), pinned: false)
        let terminal = RCApp(id: "m", name: "Terminal", path: "/System/Applications/Utilities/Terminal.app", rule: .default(for: .openIn), pinned: false)
        #expect(check.canOpen(textEdit, kinds: ["txt"]))
        #expect(!check.canOpen(textEdit, kinds: [RCOpenCheck.folder]))
        #expect(!check.canOpen(textEdit, kinds: ["txt", RCOpenCheck.folder]), "every item must fit")
        #expect(check.canOpen(terminal, kinds: [RCOpenCheck.folder]), "terminals open folders though macOS doesn't list them")
        #expect(check.canOpen(textEdit, kinds: ["zzqqxx9"]), "no app claims it: can't tell, so show")
    }

    @Test func chooseAppOpensSelectionOrWindowFolder() {
        let none = RCRequest(action: .openIn, target: "/Users/me/proj", items: [], option: RCNames.chooseApp)
        #expect(rcOpenURLs(none).map(\.path) == ["/Users/me/proj"])
        let two = RCRequest(action: .openIn, target: "/Users/me", items: ["/Users/me/a.py", "/Users/me/b"], option: RCNames.chooseApp)
        #expect(rcOpenURLs(two).map(\.lastPathComponent) == ["a.py", "b"])
        #expect(rcOpenPlan(none, on()) == nil, "choose is not an added app")
    }

    @Test func rememberingAnAppAddsItOnce() {
        var s = on()
        let a = s.rememberApp(name: "Zed", path: "/Applications/Zed.app")
        let b = s.rememberApp(name: "Zed", path: "/Applications/Zed.app")
        #expect(a == b && s.apps.count == 1)
        #expect(s.order.last == "app:" + a)
    }

    @Test func rememberingARemovedFromPlaceAppShowsItEverywhere() {
        var s = on()
        let a = s.addApp(name: "Zed", path: "/Applications/Zed.app")
        s.hide("app:" + a, at: .folder)
        _ = s.rememberApp(name: "Zed", path: "/Applications/Zed.app")
        #expect(s.items(at: .folder).map(\.id).contains("app:" + a))
    }

    @Test func chooseAppIsOnByDefaultAndSaved() throws {
        var s = on()
        #expect(s.showChooseApp)
        s.showChooseApp = false
        #expect(try JSONDecoder().decode(RCSettings.self, from: JSONEncoder().encode(s)).showChooseApp == false)
        #expect(try JSONDecoder().decode(RCSettings.self, from: Data("{}".utf8)).showChooseApp)
    }

    @Test func settingsRoundTrip() throws {
        var s = on()
        s.rules[.newFolder]!.on = false
        s.rules[.copyPath]!.fileTypes = ["py"]
        let id = s.addApp(name: "Warp", path: "/Applications/Warp.app")
        s.update("app:" + id) { $0.fileTypes = ["sh"] }
        s.order.reverse()
        s.hiddenFileTypes = [.rtf]
        let data = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(RCSettings.self, from: data) == s)
    }

    @Test func settingsMissingOrUnknownKeysFallBackToDefaults() throws {
        let json = #"{"enabled":true,"order":["copyName","formatDisk","app:gone"],"rules":{"copyName":{"on":false}}}"#
        let s = try JSONDecoder().decode(RCSettings.self, from: Data(json.utf8))
        #expect(s.enabled)
        #expect(s.order == ["copyName", "newFile", "newFolder", "cut", "paste", "copyPath", "hiddenFiles"], "unknown dropped, missing appended")
        #expect(s.rules[.copyName]!.on == false)
        #expect(s.rules[.copyName]!.places == RCAction.copyName.allowedPlaces, "missing places = default")
        #expect(s.rules[.newFile] == RCActionRule.default(for: .newFile))
        #expect(s.apps.isEmpty)
    }

    @Test func uniqueURLSkipsTakenNames() {
        let dir = URL(fileURLWithPath: "/tmp/x")
        let taken: Set<String> = ["untitled.txt", "untitled 2.txt", "untitled folder"]
        let exists = { (u: URL) in taken.contains(u.lastPathComponent) }
        #expect(rcUniqueURL(in: dir, base: "untitled", ext: "txt", exists: exists).lastPathComponent == "untitled 3.txt")
        #expect(rcUniqueURL(in: dir, base: "untitled", ext: "md", exists: exists).lastPathComponent == "untitled.md")
        #expect(rcUniqueURL(in: dir, base: "untitled folder", ext: nil, exists: exists).lastPathComponent == "untitled folder 2")
    }

    @Test func requestRoundTripsUnicodePaths() throws {
        let r = RCRequest(action: .newFile, target: "/Volumes/New Volume/naïve 📁", items: ["/Volumes/New Volume/naïve 📁/a:b.txt"], option: "md")
        let s = try #require(r.encoded())
        #expect(RCRequest.decode(s) == r)
    }

    @Test func requestOverLimitIsRejected() {
        let many = (0..<1001).map { "/tmp/\($0)" }
        #expect(RCRequest(action: .copyPath, target: "/tmp", items: many, option: nil).encoded() == nil)
        #expect(RCRequest(action: .copyPath, target: "/tmp", items: Array(many.prefix(1000)), option: nil).encoded() != nil)
    }

    @Test func badRequestDecodesToNil() {
        #expect(RCRequest.decode("not json") == nil)
        #expect(RCRequest.decode(#"{"action":"format-disk","target":"/","items":[]}"#) == nil)
    }

    private func tempDir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("rc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    @Test func moveNeverOverwrites() throws {
        let a = try tempDir(), b = try tempDir()
        try Data("moving".utf8).write(to: a.appendingPathComponent("x.txt"))
        try Data("stays".utf8).write(to: b.appendingPathComponent("x.txt"))
        let r = rcMove([a.appendingPathComponent("x.txt")], into: b)
        #expect(r.failed.isEmpty)
        #expect(r.moved.map(\.lastPathComponent) == ["x 2.txt"])
        #expect(try String(contentsOf: b.appendingPathComponent("x.txt"), encoding: .utf8) == "stays")
        #expect(try String(contentsOf: b.appendingPathComponent("x 2.txt"), encoding: .utf8) == "moving")
        #expect(!FileManager.default.fileExists(atPath: a.appendingPathComponent("x.txt").path))
    }

    @Test func packagesKeepTheirExtensionWhenTheNameIsTaken() throws {
        let d = try tempDir(), fm = FileManager.default
        for name in ["Notes.app", "v1.2"] { for sub in ["a", "b"] {
            try fm.createDirectory(at: d.appendingPathComponent("\(sub)/\(name)"), withIntermediateDirectories: true)
        } }
        let a = d.appendingPathComponent("a")
        let r = rcMove([a.appendingPathComponent("Notes.app"), a.appendingPathComponent("v1.2")], into: d.appendingPathComponent("b"))
        #expect(r.moved.map(\.lastPathComponent) == ["Notes 2.app", "v1.2 2"], "an app keeps .app; a plain folder has no extension")
    }

    @Test func moveIntoSameFolderLeavesItAlone() throws {
        let a = try tempDir()
        let f = a.appendingPathComponent("x.txt")
        try Data().write(to: f)
        let r = rcMove([f], into: a)
        #expect(r.moved.map(\.path) == [f.path] && r.failed.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: a.path) == ["x.txt"], "no copy made")
    }

    @Test func folderCannotMoveIntoItself() throws {
        let a = try tempDir()
        let sub = a.appendingPathComponent("sub/inner", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        let r = rcMove([a.appendingPathComponent("sub")], into: sub)
        #expect(r.moved.isEmpty && r.failed.count == 1)
        #expect(FileManager.default.fileExists(atPath: sub.path))
    }

    @Test func moveReportsMissingAndKeepsGoing() throws {
        let a = try tempDir(), b = try tempDir()
        try Data().write(to: a.appendingPathComponent("ok.txt"))
        let r = rcMove([a.appendingPathComponent("gone.txt"), a.appendingPathComponent("ok.txt")], into: b)
        #expect(r.failed.count == 1)
        #expect(r.moved.map(\.lastPathComponent) == ["ok.txt"])
    }

    /// To another drive macOS copies, then deletes: from a locked or read-only one the original stays.
    @Test func saysWhenOnlyTheCopyWorked() throws {
        class CantDelete: FileManager {
            override func moveItem(at a: URL, to b: URL) throws { try copyItem(at: a, to: b); throw CocoaError(.fileWriteNoPermission) }
        }
        let a = try tempDir(), b = try tempDir()
        try Data().write(to: a.appendingPathComponent("x.txt"))
        let r = rcMove([a.appendingPathComponent("x.txt")], into: b, fm: CantDelete())
        #expect(r.copied.map(\.lastPathComponent) == ["x.txt"])
        #expect(r.moved.isEmpty && r.failed.isEmpty)
    }

    /// The file manager moves nothing: without the check this would be the Mac's own drive.
    @Test func aWholeDriveIsNeverMoved() throws {
        class Still: FileManager { override func moveItem(at a: URL, to b: URL) throws { throw CocoaError(.featureUnsupported) } }
        let r = rcMove([URL(fileURLWithPath: "/System/Volumes/Data")], into: try tempDir(), fm: Still())
        #expect(r.moved.isEmpty && r.copied.isEmpty)
        #expect(r.failed.first?.1.localizedDescription == RCError.drive.localizedDescription)
    }

    /// Edge's updater keeps spare copies that open files too, and deletes them later.
    @Test func spareCopiesOfAnAppAreNotOffered() {
        let edge = URL(fileURLWithPath: "/Applications/Edge.app"), spare = URL(fileURLWithPath: "/Users/me/Library/EdgeUpdater/1/Edge.app")
        let noID = URL(fileURLWithPath: "/Applications/Odd.app")
        #expect(RCOpenCheck.withoutCopies([spare, edge, noID], main: { $0 == noID ? nil : edge }) == [edge, noID])
    }

    /// Another program takes the free name just before the move: that file is not our copy.
    @Test func aNameTakenAtTheLastMomentIsNotACopy() throws {
        class LateFile: FileManager {
            override func moveItem(at a: URL, to b: URL) throws { try Data("other".utf8).write(to: b); try super.moveItem(at: a, to: b) }
        }
        let a = try tempDir(), b = try tempDir(), mine = a.appendingPathComponent("x.txt")
        try Data("mine".utf8).write(to: mine)
        let r = rcMove([mine], into: b, fm: LateFile())
        #expect(r.failed.count == 1 && r.copied.isEmpty && r.moved.isEmpty)
        #expect(try String(contentsOf: mine, encoding: .utf8) == "mine")
        #expect(try String(contentsOf: b.appendingPathComponent("x.txt"), encoding: .utf8) == "other")
    }

    @Test func moveIntoMissingFolderFailsAll() throws {
        let a = try tempDir()
        try Data().write(to: a.appendingPathComponent("ok.txt"))
        let r = rcMove([a.appendingPathComponent("ok.txt")], into: a.appendingPathComponent("nope"))
        #expect(r.moved.isEmpty && r.failed.count == 1)
        #expect(FileManager.default.fileExists(atPath: a.appendingPathComponent("ok.txt").path))
    }

    @Test func extensionsAreCheckedBeforeUse() {
        #expect(rcValidExtension(" .YAML ") == "yaml")
        #expect(rcValidExtension("tar.gz") == nil, "one extension only")
        #expect(rcValidExtension("../x") == nil)
        #expect(rcValidExtension("") == nil)
        #expect(rcValidExtension("a b") == nil)
        #expect(rcValidExtension(String(repeating: "x", count: 17)) == nil)
    }

    @Test func customNewFileTypesAddAndRemove() {
        var s = on()
        let yaml = s.addCustomType("yaml"), json = s.addCustomType(".JSON"), again = s.addCustomType("yaml")
        let bad = s.addCustomType("../x"), builtIn = s.addCustomType("md")
        #expect(yaml && json && !again && !bad && !builtIn)
        #expect(s.customFileTypes == ["yaml", "json"])
        s.removeCustomType("yaml")
        #expect(s.customFileTypes == ["json"])
    }

    @Test func customTypesRoundTripAndBadOnesDropped() throws {
        var s = on()
        _ = s.addCustomType("csv")
        #expect(try JSONDecoder().decode(RCSettings.self, from: JSONEncoder().encode(s)) == s)
        let json = #"{"enabled":true,"customFileTypes":["toml","../evil",""]}"#
        #expect(try JSONDecoder().decode(RCSettings.self, from: Data(json.utf8)).customFileTypes == ["toml"])
    }

    @Test func createMakesCustomTypeFile() throws {
        let d = try tempDir()
        let url = try rcCreate(RCRequest(action: .newFile, target: d.path, items: [], option: "ext:yaml"))
        #expect(url.lastPathComponent == "untitled.yaml")
        #expect(try Data(contentsOf: url).isEmpty)
        #expect(throws: RCError.self) { try rcCreate(RCRequest(action: .newFile, target: d.path, items: [], option: "ext:../x")) }
    }

    // MARK: Cut badges

    @Test func cutMessageCarriesCountAndPaths() {
        let items = (0..<600).map { URL(fileURLWithPath: "/tmp/f \($0) é.txt") }
        let cut = rcCutDecode(rcCutMessage(items))
        #expect(cut.count == 600)
        #expect(cut.paths.count == 500, "badges for the first 500; the count stays exact")
        #expect(cut.paths.first == "/tmp/f 0 é.txt")
        #expect(rcCutDecode(rcCutMessage([])) == RCCut(count: 0, paths: []))
    }

    @Test func cutMessageToleratesOldAndBadInput() {
        #expect(rcCutDecode("3") == RCCut(count: 3, paths: []))
        #expect(rcCutDecode("garbage") == RCCut(count: 0, paths: []))
        #expect(rcCutDecode(nil) == RCCut(count: 0, paths: []))
    }

    // MARK: Show Hidden Files

    @Test func showHiddenFilesIsOnEmptySpaceByDefault() {
        let s = on()
        #expect(RCAction.builtIns.contains(.hiddenFiles))
        #expect(s.items(at: .empty).map(\.id).contains("hiddenFiles"))
        #expect(!s.items(at: .folder).map(\.id).contains("hiddenFiles"), "off on folders until the user adds it")
        #expect(!s.items(at: .file).map(\.id).contains("hiddenFiles"))
        #expect(RCAction.hiddenFiles.allowedPlaces == [.empty, .folder])
    }

    @Test func olderSettingsGainShowHiddenFiles() throws {
        let old = #"{"enabled":true,"order":["newFile","copyPath"]}"#
        let s = try JSONDecoder().decode(RCSettings.self, from: Data(old.utf8))
        #expect(s.order.contains("hiddenFiles"))
        #expect(s.rule("hiddenFiles")?.places == [.empty])
    }

    // MARK: Final review fixes

    @Test func requestsIntoSystemOrLibraryFoldersAreRefused() {
        let home = "/Users/me"
        let ok = RCRequest(action: .paste, target: "/Users/me/Documents", items: [], option: nil)
        #expect(rcRequestAllowed(ok, home: home))
        for bad in ["/Users/me/Library/LaunchAgents", "/Users/me/Documents/../Library/LaunchAgents", "/Library/LaunchDaemons", "/System/Library", "/usr/local/bin", "/private/etc"] {
            #expect(!rcRequestAllowed(RCRequest(action: .paste, target: bad, items: [], option: nil), home: home), "\(bad)")
        }
        let fromContainer = RCRequest(action: .cut, target: "/Users/me", items: ["/Users/me/Library/Containers/x/Data/evil.plist"], option: nil)
        #expect(!rcRequestAllowed(fromContainer, home: home), "items are checked too")
    }

    @Test func cloudFoldersInLibraryAreAllowed() {
        let lib = "/Users/me/Library"
        let allowed = { (p: String) in rcRequestAllowed(RCRequest(action: .newFile, target: p, items: [], option: "txt"), home: "/Users/me") }
        for ok in ["/Mobile Documents/com~apple~CloudDocs", "/Mobile Documents/com~apple~Preview/Documents/x", "/CloudStorage/Dropbox/x"] {
            #expect(allowed(lib + ok), "\(ok)")
        }
        for bad in ["", "/Mobile Documents", "/CloudStorage", "/Mobile Documents Evil/x", "/Mobile Documents/../LaunchAgents", "/CloudStorage/../Containers/x"] {
            #expect(!allowed(lib + bad), "\(bad)")
        }
    }

    @Test func cloudFolderComesFromAnItemInIt() {
        let root = "/Users/me/Library/Mobile Documents/", drive = root + "com~apple~CloudDocs"
        let folder = { (p: String) in rcCloudFolder(ofItem: p, home: "/Users/me") }
        #expect(folder(drive + "/Work") == drive)
        #expect(folder(drive + "/Work/a.txt") == drive + "/Work")
        #expect(folder(root + "com~apple~TextEdit/Documents") == drive)  // an app's folder, shown at the top
        #expect(folder(root + "com~apple~TextEdit/Documents/a.rtf") == root + "com~apple~TextEdit/Documents")
        #expect(folder("/Users/me/Documents/a.txt") == nil)
        #expect(folder("/Users/me/Library/Mobile Documents Evil/x") == nil)
    }

    /// The app would lose its files if its iCloud folder moved away.
    @Test func appFoldersInICloudCannotBeCut() {
        let root = "/Users/me/Library/Mobile Documents/"
        let cut = { (p: String) in rcRequestAllowed(RCRequest(action: .cut, target: root + "com~apple~CloudDocs", items: [p], option: nil), home: "/Users/me") }
        #expect(!cut(root + "com~apple~TextEdit/Documents"))
        #expect(!cut(root + "com~apple~TextEdit"))
        #expect(!cut(root + "com~apple~CloudDocs"))
        #expect(cut(root + "com~apple~TextEdit/Documents/a.rtf"))
        #expect(cut(root + "com~apple~CloudDocs/Documents"))
    }

    /// ⌘X in Finder never asks rcRequestAllowed, so the move itself must refuse them too.
    @Test func appFoldersInICloudCannotBeMoved() throws {
        let home = try tempDir().resolvingSymlinksInPath(), to = try tempDir()
        let docs = home.appendingPathComponent("Library/Mobile Documents/com~apple~TextEdit/Documents")
        try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        try Data().write(to: docs.appendingPathComponent("a.rtf"))
        #expect(rcMove([docs], into: to, home: home.path).failed.count == 1)
        #expect(FileManager.default.fileExists(atPath: docs.path))
        #expect(rcMove([docs.appendingPathComponent("a.rtf")], into: to, home: home.path).moved.count == 1, "files in it still move")
    }

    @MainActor @Test func menuItemsCallTheirTarget() {
        var s = RCSettings.default
        s.enabled = true
        s.addCustomType("yml")
        s.addApp(name: "Terminal", path: "/System/Applications/Utilities/Terminal.app")
        let h = Handler()
        func all(_ m: NSMenu?) -> [NSMenuItem] { (m?.items ?? []).flatMap { [$0] + all($0.submenu) } }
        let items = all(rcBuildMenu(s, selected: [], cutCount: 2, openCheck: RCOpenCheck(), target: h))
        #expect(items.filter { $0.action != nil && $0.submenu == nil }.allSatisfy { $0.target === h })
        #expect(items.contains { $0.title == "Paste 2 Items Here" } && items.contains { $0.title == "Show or Hide Hidden Files" })
        #expect(!items.contains { $0.title == "Cut" })
        let yml = items.first { $0.title == "YML File (.yml)" }
        #expect(yml.flatMap { rcNewFileOption(tag: $0.tag, s) } == "ext:yml")
        #expect(rcNewFileOption(tag: 999, s) == nil)
        // Finder copies the menu and loses the template flag: every icon must be a finished picture.
        #expect(items.compactMap(\.image).count > 5 && items.compactMap(\.image).allSatisfy { !$0.isTemplate })
        #expect(items.contains { $0.title.contains("Terminal") && $0.image != nil })
        // It copies every size an icon has: an app's own icon with all of them takes tens of MB.
        #expect(items.compactMap(\.image).allSatisfy { $0.representations.count <= 2 && $0.representations.allSatisfy { $0.pixelsWide <= 64 } })
    }

    @MainActor @Test func menuIconsFollowTheUsersLook() throws {
        func menu(_ change: (inout RCIconLook) -> Void) -> [NSMenuItem] {
            var s = RCSettings.default
            s.enabled = true
            s.addApp(name: "Preview", path: "/System/Applications/Preview.app")
            change(&s.icons)
            return rcBuildMenu(s, selected: [], cutCount: 0, openCheck: RCOpenCheck(), target: Handler())?.items ?? []
        }
        #expect(menu { $0.style = .none }.count > 3 && menu { $0.style = .none }.allSatisfy { $0.image == nil })
        // A color for one item leaves the others alone, also in the colorful look.
        for colorful in [false, true] {
            var look = RCIconLook()
            look.colorful = colorful
            let before = look.color(for: .copyPath)
            look.items[RCAction.newFile.rawValue] = 0x123456
            #expect(look.color(for: .newFile) == 0x123456 && look.color(for: .newFile, type: 3) == 0x123456)
            #expect(look.color(for: .copyPath) == before)
        }
        var colorful = RCIconLook()
        colorful.colorful = true
        #expect(Set(RCAction.allCases.map { colorful.color(for: $0) }).count == RCAction.allCases.count, "a different color for each item")
        // Dragging in the color picker must not keep every color it passed.
        for hex in 0..<500 { _ = rcIcon("doc", .symbol, hex, dark: true) }
        #expect(drawnIcons.count <= 200)
        // "Match menu" must be light on a dark menu and dark on a light one: read the drawn pixels.
        func brightness(_ dark: Bool) -> Double {
            let rep = rcIcon("doc.fill", .symbol, nil, dark: dark).representations[0] as! NSBitmapImageRep
            return Double(rep.colorAt(x: 32, y: 40)?.brightnessComponent ?? 0.5)
        }
        #expect(brightness(true) > 0.8 && brightness(false) < 0.3)
    }

    @Test func iconLookSurvivesSavingAndOldFiles() throws {
        let read = { (json: String) in try JSONDecoder().decode(RCSettings.self, from: Data(json.utf8)) }
        #expect(try read(#"{"enabled":true}"#).icons == RCIconLook(), "a file from before the icons had settings")
        let odd = try read(#"{"enabled":true,"showChooseApp":false,"icons":{"style":"hexagon","color":255}}"#)
        #expect(odd.icons.style == .symbol && odd.icons.color == 255 && !odd.showChooseApp)
        var s = RCSettings.default
        s.icons.style = .circle
        s.icons.lines = .bold
        s.icons.colorful = true
        s.icons.items = ["cut": 0xFF0000]
        #expect(try JSONDecoder().decode(RCSettings.self, from: JSONEncoder().encode(s)) == s)
    }

    @MainActor @Test func leavesOutWhatCantBeSentForTooManyItems() {
        var s = RCSettings.default
        s.enabled = true
        s.addApp(name: "Preview", path: "/System/Applications/Preview.app")
        func titles(_ n: Int, _ h: Handler?) -> [String] {
            let files = Array(repeating: URL(fileURLWithPath: "/a/b.txt"), count: n)
            return rcBuildMenu(s, selected: files, cutCount: 0, openCheck: RCOpenCheck(), target: h)?.items.map(\.title) ?? []
        }
        #expect(titles(RCRequest.maxItems, nil).contains("Cut") && titles(RCRequest.maxItems, nil).contains("Open in"))
        #expect(titles(RCRequest.maxItems + 1, nil) == ["Copy Path", "Copy Name"])
        #expect(titles(RCRequest.maxItems + 1, Handler()).contains("Cut"), "the app's own menu sends nothing")
    }

    @Test func savingKeepsAFileItCantRead() throws {
        let d = try tempDir(), url = d.appendingPathComponent("new/right-click.json")
        let aside = d.appendingPathComponent("new/right-click-unreadable.json")
        var s = RCSettings.default
        s.addApp(name: "A", path: "/A.app")
        try rcSaveSettings(s, to: url)
        try rcSaveSettings(s, to: url)
        #expect(try JSONDecoder().decode(RCSettings.self, from: Data(contentsOf: url)) == s)
        #expect(!FileManager.default.fileExists(atPath: aside.path), "a good file is just replaced")
        try Data("{ my apps".utf8).write(to: url)
        try rcSaveSettings(s, to: url)
        #expect(try String(contentsOf: aside, encoding: .utf8) == "{ my apps")
        #expect(try JSONDecoder().decode(RCSettings.self, from: Data(contentsOf: url)) == s)
        #expect(throws: (any Error).self) { try rcSaveSettings(s, to: url.appendingPathComponent("x.json")) }
    }

    @Test func requestThroughSymlinkIntoLibraryIsRefused() throws {
        let d = try tempDir()
        let lib = d.appendingPathComponent("Library/LaunchAgents")
        try FileManager.default.createDirectory(at: lib, withIntermediateDirectories: true)
        let link = d.appendingPathComponent("innocent")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: lib)
        let req = RCRequest(action: .paste, target: link.path, items: [], option: nil)
        #expect(!rcRequestAllowed(req, home: d.resolvingSymlinksInPath().path))
    }

    @Test func terminalsOnlyGetFolders() {
        var s = on()
        let id = s.addApp(name: "Terminal", path: "/System/Applications/Utilities/Terminal.app")
        let req = RCRequest(action: .openIn, target: "/Users/me", items: ["/Users/me/Downloads/evil.command", "/Users/me/proj"], option: id)
        let isFolder = { (p: String) in p == "/Users/me/proj" }
        let plan = rcOpenPlan(req, s, isTerminal: { _ in true }, isFolder: isFolder)
        #expect(plan?.urls.map(\.path) == ["/Users/me/Downloads", "/Users/me/proj"], "a file becomes its folder; no duplicates")
        let editor = rcOpenPlan(req, s, isTerminal: { _ in false }, isFolder: isFolder)
        #expect(editor?.urls.map(\.lastPathComponent) == ["evil.command", "proj"])
    }

    @Test func createRefusesInsideAppBundles() throws {
        let d = try tempDir()
        let app = d.appendingPathComponent("Foo.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        #expect(throws: RCError.self) { try rcCreate(RCRequest(action: .newFolder, target: app.path, items: [], option: nil)) }
        try Data().write(to: d.appendingPathComponent("x.txt"))
        let r = rcMove([d.appendingPathComponent("x.txt")], into: app)
        #expect(r.moved.isEmpty && r.failed.count == 1)
    }

    @Test func movingASymlinkMovesTheLinkItself() throws {
        let d = try tempDir()
        let code = d.appendingPathComponent("Code"), proj = code.appendingPathComponent("proj")
        let desk = d.appendingPathComponent("Desktop")
        for u in [proj, desk] { try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true) }
        let link = desk.appendingPathComponent("proj")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: proj)
        let r = rcMove([link], into: code)
        #expect(r.failed.isEmpty)
        #expect(r.moved.map(\.lastPathComponent) == ["proj 2"], "the link moved, next to its target")
        #expect(!FileManager.default.fileExists(atPath: link.path))
        let dangling = desk.appendingPathComponent("gone")
        try FileManager.default.createSymbolicLink(atPath: dangling.path, withDestinationPath: "/nonexistent/x")
        #expect(rcMove([dangling], into: code).failed.isEmpty, "a dangling link still moves")
        // One in the way takes the name, though its target is gone.
        try "hi".write(to: desk.appendingPathComponent("gone"), atomically: false, encoding: .utf8)
        #expect(rcMove([desk.appendingPathComponent("gone")], into: code).moved.first?.lastPathComponent == "gone 2")
        try FileManager.default.createSymbolicLink(atPath: code.appendingPathComponent("untitled folder").path, withDestinationPath: "/nonexistent/x")
        #expect(try rcCreate(RCRequest(action: .newFolder, target: code.path, items: [], option: nil)).lastPathComponent == "untitled folder 2")
    }

    @Test func filesWithoutExtensionDontHideApps() {
        let preview = RCApp(id: "p", name: "Preview", path: "/System/Applications/Preview.app", rule: .default(for: .openIn), pinned: false)
        #expect(RCOpenCheck().canOpen(preview, kinds: [""]), "Makefile, .gitignore: can't tell, so show")
    }

    @Test func oneBadAppEntryKeepsTheOthers() throws {
        let json = #"{"apps":[{"id":"bad","name":"X"},{"id":"ok","name":"Code","path":"/A/Code.app","rule":{"on":true,"places":["folder","someNewPlace"],"fileTypes":[]}}]}"#
        let s = try JSONDecoder().decode(RCSettings.self, from: Data(json.utf8))
        #expect(s.apps.map(\.id) == ["ok"])
        #expect(s.apps.first?.rule.places == [.folder])
    }

    @Test func createMakesUniqueFile() throws {
        let d = try tempDir()
        let old = d.appendingPathComponent("untitled.txt")
        try Data("keep me".utf8).write(to: old)
        let url = try rcCreate(RCRequest(action: .newFile, target: d.path, items: [], option: "txt"))
        #expect(url.lastPathComponent == "untitled 2.txt")
        #expect(try Data(contentsOf: url).isEmpty)
        #expect(try String(contentsOf: old, encoding: .utf8) == "keep me", "existing file untouched")
    }

    @Test func createMakesFolder() throws {
        let d = try tempDir()
        let url = try rcCreate(RCRequest(action: .newFolder, target: d.path, items: [], option: nil))
        var isDir: ObjCBool = false
        #expect(url.lastPathComponent == "untitled folder")
        #expect(FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue)
    }

    @Test func createFailsOnMissingTarget() throws {
        let d = try tempDir().appendingPathComponent("gone")
        #expect(throws: (any Error).self) { try rcCreate(RCRequest(action: .newFile, target: d.path, items: [], option: "md")) }
        #expect(!FileManager.default.fileExists(atPath: d.path))
    }

    @Test func createFailsOnReadOnlyFolder() throws {
        let d = try tempDir()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: d.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: d.path) }
        #expect(throws: (any Error).self) { try rcCreate(RCRequest(action: .newFolder, target: d.path, items: [], option: nil)) }
    }

    @Test func createRejectsUnknownFileType() throws {
        let d = try tempDir()
        #expect(throws: (any Error).self) { try rcCreate(RCRequest(action: .newFile, target: d.path, items: [], option: "../../evil")) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: d.path).isEmpty)
    }

    @Test func fileTypeGroupsCoverEveryTypeOnce() {
        let grouped = RCFileGroup.allCases.flatMap(\.types)
        #expect(grouped.count == RCFileType.allCases.count)
        #expect(Set(grouped) == Set(RCFileType.allCases))
        #expect(RCFileGroup.text.types == [.txt, .rtf, .md])
        #expect(RCFileGroup.code.types == [.html, .css, .js, .py, .swift, .sh])
    }

    @Test func createRichTextIsValidRTF() throws {
        let d = try tempDir()
        let url = try rcCreate(RCRequest(action: .newFile, target: d.path, items: [], option: "rtf"))
        #expect(url.lastPathComponent == "untitled.rtf")
        #expect(try String(contentsOf: url, encoding: .ascii).hasPrefix(#"{\rtf1"#), "TextEdit opens it")
    }

    @Test func createCodeFilesAreEmpty() throws {
        let d = try tempDir()
        for t in [RCFileType.css, .js] {
            let url = try rcCreate(RCRequest(action: .newFile, target: d.path, items: [], option: t.rawValue))
            #expect(url.pathExtension == t.rawValue)
            #expect(try Data(contentsOf: url).isEmpty)
        }
    }

    @Test func pluginkitState() {
        #expect(rcPluginkitIsOn("+    io.github.usmannoor90.Tapwise.FinderExtension(2.0.2)\n") == true)
        #expect(rcPluginkitIsOn("-    io.github.usmannoor90.Tapwise.FinderExtension(2.0.2)\n") == false)
        #expect(rcPluginkitIsOn("     io.github.usmannoor90.Tapwise.FinderExtension(2.0.2)\n") == false, "registered, never switched")
        #expect(rcPluginkitIsOn("  (no matches)\n") == nil, "not registered at all")
    }

    @Test func windowsPath() {
        #expect(rcWindowsPath("/Users/me/a b/c.txt") == #"\Users\me\a b\c.txt"#)
        #expect(rcWindowsPath("/Volumes/New Volume/x") == #"New Volume:\x"#)
        #expect(rcWindowsPath("/Volumes/USB") == #"USB:\"#)
    }
}

/// Any local program can post a request, and any app can listen to the ones the
/// extension sends. So the secret never travels: each request carries a signature
/// made with it, a time and a one-time value, and a copied request can't be reused.
struct RCSignTests {
    let secret = String(repeating: "a1", count: 32)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let req = RCRequest(action: .cut, target: "/Users/me", items: ["/Users/me/naïve 📁/a.txt"], option: nil)

    /// Signs, then sends it through JSON like the real broadcast.
    func sent(_ r: RCRequest, secret: String? = nil, at t: Date? = nil, nonce: String = "n1") throws -> RCRequest {
        let signed = rcSign(r, secret: secret ?? self.secret, now: t ?? now, nonce: nonce)
        #expect(signed.token != secret ?? self.secret, "the secret itself is never sent")
        let json = try #require(signed.encoded())
        return try #require(RCRequest.decode(json))
    }

    @Test func aSignedRequestIsAccepted() throws {
        #expect(RCVerifier(secret: secret).accept(try sent(req), now: now))
    }

    @Test func changedOrForeignRequestsAreRefused() throws {
        let v = RCVerifier(secret: secret)
        var changed = try sent(req)
        changed.target = "/Volumes/USB"
        #expect(!v.accept(changed, now: now), "a copied signature on another request")
        #expect(!v.accept(try sent(req, secret: String(repeating: "b2", count: 32), nonce: "n2"), now: now), "wrong secret")
        #expect(!v.accept(req, now: now), "not signed at all")
    }

    @Test func aCopiedRequestCanNotBeReplayed() throws {
        let v = RCVerifier(secret: secret)
        let r = try sent(req)
        #expect(v.accept(r, now: now))
        #expect(!v.accept(r, now: now.addingTimeInterval(1)), "same one-time value again")
    }

    @Test func oldRequestsAreRefused() throws {
        let v = RCVerifier(secret: secret)
        #expect(!v.accept(try sent(req, at: now.addingTimeInterval(-30)), now: now), "sent 30 s ago")
        #expect(!v.accept(try sent(req, at: now.addingTimeInterval(30), nonce: "n2"), now: now), "from the future")
        #expect(v.accept(try sent(req, at: now.addingTimeInterval(-3), nonce: "n3"), now: now), "a slow start is fine")
    }

    @Test func noSecretOnFileRefusesEverything() throws {
        #expect(!RCVerifier(secret: nil).accept(try sent(req), now: now))
        #expect(!RCVerifier(secret: "").accept(rcSign(req, secret: "", now: now, nonce: "x"), now: now))
    }
}

/// The cut broadcast reaches every app: it says how many, never which files.
struct RCCutBroadcastTests {
    @Test func onlyTheCountIsBroadcast() {
        let items = [URL(fileURLWithPath: "/Users/me/Taxes 2026/return.pdf"), URL(fileURLWithPath: "/Users/me/b.txt")]
        let b = rcCutBroadcast(items)
        #expect(!b.contains("Taxes") && !b.contains("/"))
        #expect(rcCutDecode(b) == RCCut(count: 2, paths: []))
    }
}

/// Finder asks every running copy of the extension for its menu; only one may answer.
@Suite struct RCMenuClaimTests {
    @Test func secondCopyOnTheSameRightClickStaysQuiet() {
        #expect(!rcClaimMenu(last: "100.0 11", now: 100.05, pid: 22))
    }
    @Test func firstClaimAndLaterRightClicksAnswer() {
        #expect(rcClaimMenu(last: nil, now: 100, pid: 22))
        #expect(rcClaimMenu(last: "100.0 11", now: 101.5, pid: 22))  // next right-click, any copy
        #expect(rcClaimMenu(last: "100.0 22", now: 100.05, pid: 22))  // asked again itself
        #expect(rcClaimMenu(last: "10000.0 11", now: 6400, pid: 22), "the Mac's clock was set back an hour")
    }
    @Test func unreadableClaimDoesNotHideTheMenu() {
        #expect(rcClaimMenu(last: "garbage", now: 100, pid: 22))
    }
}

@Test func findsWhatATypedPathLeadsTo() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent("typed-\(UUID().uuidString)").standardizedFileURL.path
    defer { try? fm.removeItem(atPath: home) }
    try fm.createDirectory(atPath: home + "/My Folder/Thing.app/Contents", withIntermediateDirectories: true)
    fm.createFile(atPath: home + "/My Folder/It's 100%.txt", contents: nil)
    func find(_ s: String) -> String? {
        rcFindTyped(s, home: home, in: home + "/My Folder").map { String($0.url.path.dropFirst(home.count)) + ($0.folder ? " folder" : " file") }
    }
    #expect(find(home + "/My Folder") == "/My Folder folder")
    #expect(find("  \(home)/My Folder/\n") == "/My Folder folder")
    #expect(find("~") == " folder")
    #expect(find("~/My Folder") == "/My Folder folder")
    #expect(find("\"~/My Folder\"") == "/My Folder folder")
    #expect(find("\u{201C}~/My Folder\u{201D}") == "/My Folder folder")
    #expect(find(#"~/My\ Folder/It\'s\ 100%.txt"#) == "/My Folder/It's 100%.txt file")
    #expect(find("file://\(home)/My%20Folder") == "/My Folder folder")
    #expect(find("It's 100%.txt") == "/My Folder/It's 100%.txt file")
    #expect(find("..") == " folder")
    #expect(find("~/My Folder/Thing.app") == "/My Folder/Thing.app file")  // an app opens, not its insides
    for none in ["", "  ", "\"", "\"\"", "/no/such/place", "~nobody", "https://apple.com", #"C:\Users"#] { #expect(find(none) == nil) }
    #expect(rcIsWindowsPath(#"C:\Users\me"#) && rcIsWindowsPath(#""\\server\share""#))
    #expect(!rcIsWindowsPath(#"~/My\ Folder"#) && !rcIsWindowsPath("/Users/me"))
}

@Test func suggestsWhatAHalfTypedPathMeans() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent("suggest-\(UUID().uuidString)").standardizedFileURL.path
    defer { try? fm.removeItem(atPath: home) }
    for d in ["Documents/Work", "Downloads", "Old Downloads", "Day 1/Notes", "Day 10", "My Folder", ".secret", "Thing.app/Contents"] {
        try fm.createDirectory(atPath: home + "/" + d, withIntermediateDirectories: true)
    }
    for f in ["Do it.txt", "Day 1/a.txt", "My Folder/été.txt"] { fm.createFile(atPath: home + "/" + f, contents: nil) }
    func tab(_ s: String, in folder: String = "", limit: Int = 20, files: Bool = true) -> [String] {
        rcPathMatches(s, home: home, in: home + folder, limit: limit, files: files).map { $0.text.replacingOccurrences(of: home, with: "HOME") }
    }
    #expect(tab("~/Do") == ["~/Documents/", "~/Downloads/", "~/Do it.txt", "~/Old Downloads/"])  // folders first, names that start with it first
    #expect(tab("~/down") == ["~/Downloads/", "~/Old Downloads/"])
    #expect(tab(home + "/Doc") == ["HOME/Documents/"])  // written the way it was typed
    #expect(tab("~/Documents/") == ["~/Documents/Work/"])
    #expect(tab("~/Day 1") == ["~/Day 1/Notes/", "~/Day 1/a.txt", "~/Day 10/"])  // what is in it, then what it may still become
    #expect(tab("\"~/My Fol") == ["~/My Folder/"] && tab(#"~/My\ Fol"#) == ["~/My Folder/"])
    #expect(tab("~/My Folder/ete") == ["~/My Folder/été.txt"])
    #expect(tab("~/Thi") == ["~/Thing.app"] && tab("~/Thing.app/") == [])  // an app is a file here
    #expect(tab("~/.s") == ["~/.secret/"] && !tab("~/").contains("~/.secret/"))
    #expect(tab("down", in: "/Documents") == ["~/Downloads/", "~/Old Downloads/"])  // a word alone: home too
    #expect(tab("wor", in: "/Documents") == ["HOME/Documents/Work/"])
    #expect(tab("down", in: "/") == tab("down") && tab("down").count == 2)  // Finder ends a folder in "/": still the home folder, not looked in twice
    #expect(tab("~/Do", files: false) == ["~/Documents/", "~/Downloads/", "~/Old Downloads/"] && tab("~/Thi", files: false) == [])  // folders only: an app isn't one
    #expect(tab("", limit: 2) == ["~/Day 1/", "~/Day 10/"])
    #expect(tab("/no/such/pla") == [] && tab("~/nothing") == [] && tab("~/Do it.txt") == [])
}

@Test func aWrongPathShowsWhereItStops() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent("near-\(UUID().uuidString)").standardizedFileURL.path
    defer { try? fm.removeItem(atPath: home) }
    try fm.createDirectory(atPath: home + "/My Folder/Work", withIntermediateDirectories: true)
    fm.createFile(atPath: home + "/a.txt", contents: nil)
    func near(_ s: String) -> [String]? {
        rcNearestFolder(s, home: home, in: home + "/My Folder").map { [$0.path.replacingOccurrences(of: home, with: "HOME"), $0.missing] }
    }
    #expect(near("~/My Foldr/Work/x") == ["HOME", "My Foldr"])
    #expect(near(#"~/My\ Folder/Wrk/"#) == ["HOME/My Folder", "Wrk"] && near("\"~/My Folder/Wrk") == ["HOME/My Folder", "Wrk"])
    #expect(near("Work/x") == ["HOME/My Folder/Work", "x"] && near("/no-such-place/x") == ["/", "no-such-place"])
    for none in ["", "xyz", "~/My Folder", "~/a.txt/x", "https://apple.com/x"] { #expect(near(none) == nil) }
}

/// Finder shows apps' folders in iCloud Drive, but on the disk they are beside it.
@Test func iCloudDriveShowsTheAppsFolders() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent("cloud-\(UUID().uuidString)").standardizedFileURL.path
    defer { try? fm.removeItem(atPath: home) }
    let root = home + "/Library/Mobile Documents/", drive = root + "com~apple~CloudDocs"
    for d in ["com~apple~CloudDocs/Work", "com~apple~CloudDocs/Documents", "com~apple~TextEdit/Documents/Letters", "com~unused/Documents", "com~nothing"] {
        try fm.createDirectory(atPath: root + d, withIntermediateDirectories: true)
    }
    var unused = URL(fileURLWithPath: root + "com~unused"), hidden = URLResourceValues()
    hidden.isHidden = true
    try unused.setResourceValues(hidden)
    func list(_ path: String) -> [String] {
        rcPathMatches(path, home: home, in: home, limit: 20).map { $0.url.standardizedFileURL.path.replacingOccurrences(of: root, with: "") }.sorted()
    }
    #expect(list(drive + "/") == ["com~apple~CloudDocs/Documents", "com~apple~CloudDocs/Work", "com~apple~TextEdit/Documents"])
    #expect(list(root + "com~apple~TextEdit/Documents/") == ["com~apple~TextEdit/Documents/Letters"])
    #expect(rcFolderAround(root + "com~apple~TextEdit/Documents", home: home) == drive, "out of an app's folder: iCloud Drive")
    #expect(rcFolderAround(drive + "/Work", home: home) == drive && rcFolderAround(drive, home: home) == home)
    #expect(rcFolderAround("/Volumes/Disk/A", home: home) == "/Volumes/Disk")
}

@Test func returnDoesWhatTheUserPicked() {
    #expect(PathBar.ways(0) == [.here, .tab, .window] && PathBar.ways(1) == [.tab, .here, .window] && PathBar.ways(2) == [.window, .here, .tab])
    #expect(Choice.pathReturn.options.map(\.value) == PathBar.Way.allCases.map(\.rawValue))
}

/// The times are from real clicks.
@Test func aSecondClickOnTheButtonClosesTheBox() {
    #expect(PathBar.wasOpen(opened: 23.78, closed: 24.65, now: 24.69))  // the click closed it just now: it stays closed
    #expect(!PathBar.wasOpen(opened: 9.42, closed: 10.55, now: 11.71))  // closed by a click elsewhere, a second before: it opens
    #expect(PathBar.wasOpen(opened: 5, closed: 9, now: 9))  // still open, while it was reading a folder: it closes
    #expect(!PathBar.wasOpen(opened: 5, closed: 5.2, now: 5.25))  // a double-click: it opens
    #expect(!PathBar.wasOpen(opened: 0, closed: 0, now: 100))  // the first time
}

@Test func leftGoesOutOfTheFolderAndPicksIt() {
    let home = NSHomeDirectory(), m = PathBarModel()
    func row(_ path: String, folder: Bool = true) -> PathRow {
        PathRow(match: RCPathMatch(url: URL(fileURLWithPath: path, isDirectory: folder), folder: folder, text: path), icon: NSImage())
    }
    func outside(_ text: String, _ target: String?, _ rows: [PathRow] = []) -> [String]? {
        m.begin(in: text)
        m.answer(target: target.map { (URL(fileURLWithPath: $0, isDirectory: true), true) }, matches: rows)
        return m.outside.map { [$0.text, $0.from.path] }
    }
    #expect(outside("~/Documents/", home + "/Documents") == ["~/", home + "/Documents"])
    #expect(outside("/Volumes/Disk/A/", "/Volumes/Disk/A") == ["/Volumes/Disk/", "/Volumes/Disk/A"])
    #expect(outside("~/", home) == [(home as NSString).deletingLastPathComponent + "/", home])  // above the home folder "~" has no meaning
    #expect(outside("/Users/", "/Users") == ["/", "/Users"])
    #expect(outside("/", "/") == nil && outside("/nothing", nil) == nil)
    #expect(outside("~/Do", nil, [row(home + "/Documents")]) == [(home as NSString).deletingLastPathComponent + "/", home])  // half typed: the list shows the home folder

    m.begin(in: "/Volumes/Disk/")
    m.cameFrom = URL(fileURLWithPath: "/Volumes/Disk/B", isDirectory: true)
    m.answer(target: (URL(fileURLWithPath: "/Volumes/Disk", isDirectory: true), true), matches: [row("/Volumes/Disk/A"), row("/Volumes/Disk/B")])
    #expect(m.picked == 1)
    #expect(m.browsing)
    m.text = "/Vol"  // typing: ← moves the cursor again
    #expect(!m.browsing && m.cameFrom == nil)
}

@Test func theBoxStaysInsideFindersWindow() {
    func across(_ mouse: CGFloat, _ window: ClosedRange<CGFloat>?) -> [CGFloat] {
        let a = PathBar.across(mouse: mouse, window: window, screen: 0...1500)
        return [a.x, a.width]
    }
    #expect(across(800, 100...1300) == [280, 560])   // under the button
    #expect(across(1280, 100...1300) == [730, 560])  // the button is at the window's right edge
    #expect(across(150, 100...1300) == [110, 560])   // and at its left
    #expect(across(620, 100...640) == [110, 520])    // a small window: a smaller box
    #expect(across(1490, 1000...1900) == [1010, 480])  // the window is partly off the screen
    #expect(across(1490, nil) == [930, 560])         // the window wasn't found: only the screen counts
}

@Test func theBoxOpensWhatItShows() {
    let m = PathBarModel(), here = (url: URL(fileURLWithPath: "/a", isDirectory: true), folder: true)
    let rows = ["b", "c"].map { PathRow(match: RCPathMatch(url: URL(fileURLWithPath: "/a/" + $0), folder: false, text: "/a/" + $0), icon: NSImage()) }
    m.begin(in: "/a")
    m.answer(target: here, matches: rows)
    #expect(m.picked == nil && m.goal?.url == here.url)  // the text leads somewhere: that is what Return opens
    m.move(1); m.move(1); m.move(1)
    #expect(m.goal?.url.path == "/a/c")
    m.move(-1); m.move(-1)
    #expect(m.goal?.url == here.url)
    m.move(1)
    m.text = "/a/x"
    #expect(m.picked == nil)  // the choice was for the old text
    m.answer(target: nil, matches: rows)
    #expect(m.goal?.url.path == "/a/b")
    m.move(-1)
    #expect(m.goal?.url.path == "/a/b")
    m.answer(target: nil, matches: rows, problem: "There is no x")
    #expect(m.goal == nil, "a wrong path: Return opens nothing from the list")
    m.move(1)
    #expect(m.goal?.url.path == "/a/b")
    m.answer(target: nil, matches: [])
    #expect(m.goal == nil && m.problem == nil)
    // Keys pressed before the answer wait for it, in order, but not once the text changed.
    m.reading = true
    m.ready { m.move(1) }
    m.ready { m.move(1) }
    #expect(m.picked == nil)
    m.answer(target: here, matches: rows)
    #expect(m.goal?.url.path == "/a/c")
    var opened = 0
    m.reading = true
    m.ready { opened += 1 }
    m.text = "/a/y"
    m.answer(target: here, matches: [])
    #expect(opened == 0)
    // Tab, then Return: Return waits for what Tab wrote.
    m.reading = true
    m.ready { m.text = "/a/z"; m.reading = true }
    m.ready { opened += 1 }
    m.answer(target: here, matches: rows)
    #expect(opened == 0)
    m.answer(target: here, matches: rows)
    #expect(opened == 1)
}

/// With ⌘ still on the key that goes up, macOS thinks it is held, and the next tap is a ⌘-click.
@Test func aPressedShortcutIsLetGo() {
    #expect(RightClickActions.keyPress(47, [.maskCommand, .maskShift]).map { $0.flags.contains(.maskCommand) } == [true, false])
}
