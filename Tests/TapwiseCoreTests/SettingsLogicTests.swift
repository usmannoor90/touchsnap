import Foundation
import Metal
import Testing
@testable import Tapwise
@testable import TapwiseCore

/// Settings that never reach the disk: a real store leaves a file in Library/Preferences, also after it is removed.
private final class InMemory: UserDefaults {
    private var kept: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { kept[key] }
    override func set(_ value: Any?, forKey key: String) { kept[key] = value }
    override func set(_ value: Bool, forKey key: String) { kept[key] = value }
    override func set(_ value: Int, forKey key: String) { kept[key] = value }
    override func removeObject(forKey key: String) { kept[key] = nil }
}

struct SettingsLogicTests {
    /// A backup brings back what was saved, and a wrong or foreign file changes nothing it shouldn't.
    @Test func aBackupBringsTheSettingsBack() throws {
        let old = InMemory(), new = InMemory()
        old.set(false, forKey: "tapDrag")
        old.set(0x123456, forKey: "rippleOwnColor")
        old.set("secret", forKey: "somethingElse")
        var menu = RCSettings.default
        menu.addApp(name: "TextEdit", path: "/System/Applications/TextEdit.app")
        let file = try Prefs.backup(of: old, menu: menu)
        #expect(!String(decoding: file, as: UTF8.self).contains("secret"))

        new.set(5, forKey: "shelfSpot1")  // not in the backup: back to its standard
        #expect(try Prefs.restore(file, to: new) == menu)
        #expect(new.object(forKey: "tapDrag") as? Bool == false)
        #expect(new.object(forKey: "rippleOwnColor") as? Int == 0x123456)
        #expect(new.object(forKey: "shelfSpot1") == nil)

        let foreign = try PropertyListSerialization.data(fromPropertyList: ["settings": ["somethingElse": 1, "tapDrag": ["a list"]],
                                                                             "rightClickMenu": JSONEncoder().encode(menu)], format: .xml, options: 0)
        _ = try Prefs.restore(foreign, to: new)
        #expect(new.object(forKey: "somethingElse") == nil && !(new.object(forKey: "tapDrag") is [String]))

        new.set(true, forKey: "tapDrag")
        #expect(throws: (any Error).self) { try Prefs.restore(Data("no list".utf8), to: new) }
        #expect(throws: (any Error).self) { try Prefs.restore(PropertyListSerialization.data(fromPropertyList: ["other": 1], format: .xml, options: 0), to: new) }
        #expect(new.object(forKey: "tapDrag") as? Bool == true)
    }

    /// Each of these is forgotten, or in somebody's way, when the app starts again.
    @Test func startsFreshOnlyWhenNothingIsLost() {
        func can(working: Bool = true, updating: Bool = false, boxOpen: Bool = false, cut: Int = 0, shelved: Int = 0,
                 moves: Int = 0, buttonDown: Bool = false, window: Bool = true, idle: Double = 11) -> Bool {
            canStartFresh(working: working, updating: updating, boxOpen: boxOpen, cut: cut, shelved: shelved,
                          moves: moves, buttonDown: buttonDown, window: window, idle: idle)
        }
        #expect(can())
        #expect(!can(working: false) && !can(updating: true) && !can(boxOpen: true) && !can(cut: 1) && !can(shelved: 1))
        #expect(!can(moves: 1) && !can(buttonDown: true) && !can(idle: 9))
        #expect(can(window: false, idle: 301) && !can(window: false, idle: 299), "after the menu or a box: five minutes")
    }

    @Test func storedPageMapsEveryKnownName() {
        for p in SettingsPage.allCases { #expect(SettingsPage(stored: p.rawValue, setupDone: true) == p) }
        #expect(SettingsPage(stored: "Trackpad", setupDone: true) == .tapping)
        #expect(SettingsPage(stored: "Gestures", setupDone: true) == .tapping)
        #expect(SettingsPage(stored: "Finder", setupDone: true) == .rightClickMenu)
        #expect(SettingsPage(stored: "Finder & System", setupDone: true) == .rightClickMenu)
        #expect(SettingsPage(stored: "LiftDrop", setupDone: true) == .general)
        #expect(SettingsPage(stored: "About", setupDone: true) == .about)
        #expect(SettingsPage(stored: "Get Started", setupDone: true) == .general, "2.4-2.8: merged into General")
        #expect(SettingsPage(stored: nil, setupDone: false) == .general)
        #expect(SettingsPage(stored: "garbage", setupDone: false) == .general)
        #expect(SettingsPage(stored: nil, setupDone: true) == .tapping)
    }

    @Test func generalIsFirst() {
        #expect(SettingsGroup.allCases.first?.pages == [.general])
    }

    @Test func groupsCoverEveryPageOnce() {
        #expect(SettingsGroup.allCases.flatMap(\.pages) == SettingsPage.allCases)
    }

    @Test func setupIssuesListOnlyWhatsWrongInOrder() {
        #expect(setupIssues(granted: true, macTapToClickOn: false, macDraggingOn: false).isEmpty)
        #expect(setupIssues(granted: false, macTapToClickOn: true, macDraggingOn: true) == [.accessibility, .macTapToClick, .macDragging])
        #expect(setupIssues(granted: true, macTapToClickOn: false, macDraggingOn: true) == [.macDragging])
    }

    /// The Mac compiles the ripples' shader only when the app runs, and a mistake in it leaves plain rings without a word.
    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func rippleShaderCompiles() throws {
        let file = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../Sources/Tapwise/RippleGPU.swift").standardized
        let parts = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\"\"\"")
        try #require(parts.count == 3)
        let library = try #require(MTLCreateSystemDefaultDevice()).makeLibrary(source: parts[1], options: nil)
        #expect(Set(library.functionNames) == ["cover", "ripple"])
    }

    /// Every ripple color keeps its light, middle and dark shades apart, so it shows on any background.
    @Test func rippleColorsKeepTheirDepth() {
        #expect(RippleColor.green.tint(0x0B7148) == 0x0B7148 && RippleColor.ocean.tint(0x0B7148) == 0x0D61A8)
        for own in [0xFF0000, 0x0000FF, 0xFFFF00, 0x000000, 0xFFFFFF, 0x808080, 0xE0457B] {
            for c in RippleColor.allCases {
                let l = [0x054A2D, 0x1F9A68, 0xA5F3CB].map { OKLCH(c.tint($0, own: own)).l }
                #expect(l[0] < 0.42 && (0.5...0.7).contains(l[1]) && l[2] > 0.85, "\(c.title) \(String(own, radix: 16)) \(l)")
            }
        }
    }
}
