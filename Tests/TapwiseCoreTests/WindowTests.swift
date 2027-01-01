import AppKit
import SwiftUI
import Testing
@testable import Tapwise
@testable import TapwiseCore

/// Real windows, for the macOS versions nobody here has. Only on GitHub's Macs: the pages read and may save the user's own settings.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["CI"] != nil)) @MainActor struct WindowTests {
    private func wait(_ seconds: Double) { RunLoop.main.run(until: Date() + seconds) }

    /// All words in a window, asked for as VoiceOver does.
    private func words(_ el: AXUIElement, depth: Int = 0) -> [String] {
        guard depth < 60 else { return [] }
        return [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { axValue(el, $0) as? String }
            + (axValue(el, kAXChildrenAttribute) as? [AXUIElement] ?? []).flatMap { words($0, depth: depth + 1) }
    }

    /// The settings window crashed in Accessibility on a Mac with macOS 27.3.1 (pull request 109).
    @Test func everyPageOpensAndCanBeRead() {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.finishLaunching()  // before that macOS says the app has no windows
        let app = AXUIElementCreateApplication(getpid())
        for page in SettingsPage.allCases {
            let w = NSWindow(contentViewController: NSHostingController(rootView: RootView(page: page)))
            w.isReleasedWhenClosed = false
            w.orderFrontRegardless()
            wait(0.7)
            let all = (axValue(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).flatMap { words($0) }
            #expect(all.count > 20, "\(page.rawValue): the list of pages alone has fewer")
            w.orderOut(nil)
        }
    }

    /// They tell us which Mac a bug report is from.
    @Test func diagnosticsNameTheMac() {
        #expect(Engine.shared.diagnostics().contains { $0.0 == "Mac" && $0.1 != "unknown" })
    }

    /// Return, Delete and Go to Path know these windows by this name.
    @Test func openAndSaveWindowsHaveTheirNames() {
        for (panel, kind) in [(NSOpenPanel(), FilePicker.open), (NSSavePanel(), .save)] {
            panel.orderFrontRegardless()
            wait(0.5)
            #expect(panel.accessibilityIdentifier() == kind.rawValue)
            panel.orderOut(nil)  // `cancel` ends the whole test run
        }
    }
}
