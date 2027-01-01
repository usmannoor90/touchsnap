import AppKit
import SwiftUI
import Testing
@testable import Tapwise
@testable import TapwiseCore

#if arch(x86_64)
private let intel = true
#else
private let intel = false
#endif

/// Real windows, for the macOS versions nobody here has. Only on GitHub's Macs: the pages read and may save the user's own settings.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] != nil)) @MainActor struct WindowTests {
    private func wait(_ seconds: Double) { RunLoop.main.run(until: Date() + seconds) }

    /// All words in a window, asked for as VoiceOver does.
    private func words(_ el: AXUIElement, depth: Int = 0) -> [String] {
        guard depth < 60 else { return [] }
        return [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { axValue(el, $0) as? String }
            + (axValue(el, kAXChildrenAttribute) as? [AXUIElement] ?? []).flatMap { words($0, depth: depth + 1) }
    }

    /// The settings window crashed in Accessibility on a Mac with macOS 27.3.1 (pull request 109).
    @Test(.disabled(if: intel, "Apple's own drawing code crashes on GitHub's virtual Intel Mac: its graphics chip has no architecture")) func everyPageOpensAndCanBeRead() {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.finishLaunching()  // before that macOS says the app has no windows
        let app = AXUIElementCreateApplication(getpid())
        for page in SettingsPage.allCases {
            let w = NSWindow(contentViewController: NSHostingController(rootView: RootView(page: page)))
            w.isReleasedWhenClosed = false
            w.orderFrontRegardless()
            let enough = SettingsPage.allCases.count + 10  // the list of pages alone has fewer
            var all: [String] = []
            for _ in 0..<25 where all.count <= enough {  // a busy Mac answers late
                wait(0.2)
                all = (axValue(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).flatMap { words($0) }
            }
            #expect(all.count > enough, "\(page.rawValue) has only \(all.count) words")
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
