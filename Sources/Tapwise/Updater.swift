import AppKit
import Security
import SwiftUI
import TapwiseCore

/// Checks GitHub for a newer TouchSnap, downloads it, installs it only if it is
/// signed with the same certificate as this copy, and relaunches.
final class Updater: ObservableObject {
    enum State: Equatable {
        case idle, checking, upToDate, available(UpdateOffer), downloading(Double), installing
        case failed(String)
    }
    static let shared = Updater()
    @Published private(set) var state = State.idle
    private var progress: NSKeyValueObservation?

    private var current: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev" }

    static let dailyKey = "checkUpdatesDaily"
    private static let lastCheckKey = "lastUpdateCheck"

    /// Looks for an update at launch and then once a day, unless switched off.
    func startDailyCheck() {
        checkIfDue()
        // Hourly, so a Mac that was asleep or offline catches up.
        Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in self?.checkIfDue() }
    }

    private func checkIfDue() {
        let d = UserDefaults.standard
        guard !busy, updateCheckDue(daily: d.bool(forKey: Self.dailyKey), last: d.object(forKey: Self.lastCheckKey) as? Date) else { return }
        check(quietly: true)
    }

    private var busy: Bool {
        switch state {
        case .checking, .downloading, .installing: return true
        case .idle, .upToDate, .available, .failed: return false
        }
    }

    /// Quietly: only a found update shows; anything else leaves the page as it was.
    func check(quietly: Bool = false) {
        if !quietly { state = .checking; failedPage = nil }
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/usmannoor90/touchsnap/releases/latest")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: req) { data, response, error in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async {
                let result: State
                if let data, ok, error == nil {
                    do {
                        result = try updateOffer(fromRelease: data, current: self.current).map(State.available) ?? .upToDate
                        UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)  // not after a failure: try again next hour
                    } catch UpdateProblem.nothingToInstall {
                        result = .failed("A newer TouchSnap is out, but its download isn\u{2019}t ready yet. Try again in a few minutes.")
                    } catch {
                        result = .failed("Couldn\u{2019}t read GitHub\u{2019}s answer. Try again later.")
                    }
                } else {
                    result = .failed("Couldn\u{2019}t reach GitHub. Check your connection and try again.")
                }
                if quietly {
                    // The user may have started a check or an install meanwhile.
                    guard case .available = result, !self.busy else { return }
                }
                self.state = result
            }
        }.resume()
    }

    func install(_ offer: UpdateOffer) {
        state = .downloading(0)
        let task = URLSession.shared.downloadTask(with: offer.zip) { file, response, error in
            guard let file, error == nil, (response as? HTTPURLResponse)?.statusCode == 200 else {
                DispatchQueue.main.async { self.fail("The download didn\u{2019}t finish.", offer) }; return
            }
            // The temporary file is deleted when this handler returns: move it first.
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("TouchSnap-update-\(UUID().uuidString)")
            let zip = dir.appendingPathComponent("TouchSnap.zip")
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: file, to: zip)
            } catch {
                try? FileManager.default.removeItem(at: dir)
                DispatchQueue.main.async { self.fail(error.localizedDescription, offer) }; return
            }
            DispatchQueue.main.async { self.state = .installing }
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Self.replaceSelf(with: zip, in: dir, version: offer.version)
                DispatchQueue.main.async {
                    if let problem = result { self.fail(problem, offer) } else { Self.relaunch() }
                }
            }
        }
        progress = task.progress.observe(\.fractionCompleted) { p, _ in
            DispatchQueue.main.async { if case .downloading = self.state { self.state = .downloading(p.fractionCompleted) } }
        }
        task.resume()
    }

    private func fail(_ why: String, _ offer: UpdateOffer) {
        state = .failed(why + " You can download it from the release page instead.")
        failedPage = offer.page
    }
    private(set) var failedPage: URL?

    /// Unzips, checks the new app, swaps it in. Returns a problem, or nil on success.
    private static func replaceSelf(with zip: URL, in dir: URL, version: String) -> String? {
        // The zip, and the new app if it wasn't moved in: never needed again.
        defer { try? FileManager.default.removeItem(at: dir) }
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", zip.path, dir.path]
        do { try unzip.run() } catch { return "Couldn\u{2019}t unpack the update." }
        unzip.waitUntilExit()
        let new = dir.appendingPathComponent("TouchSnap.app")
        guard unzip.terminationStatus == 0, let bundle = Bundle(url: new),
              bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
              bundle.infoDictionary?["CFBundleShortVersionString"] as? String == version
        else { return "The download isn\u{2019}t TouchSnap \(version)." }
        guard signedLikeMe(new) else { return "The download isn\u{2019}t signed by TouchSnap, so it wasn\u{2019}t installed." }
        do {
            _ = try FileManager.default.replaceItemAt(Bundle.main.bundleURL, withItemAt: new)
        } catch {
            return "TouchSnap couldn\u{2019}t replace itself in \(Bundle.main.bundleURL.deletingLastPathComponent().path)."
        }
        return nil
    }

    /// The new app must meet this copy's own signing requirement (same app id and
    /// certificate). A development build signed ad hoc never matches, so it never updates.
    private static func signedLikeMe(_ app: URL) -> Bool {
        var me: SecCode?, mine: SecStaticCode?, requirement: SecRequirement?, theirs: SecStaticCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me,
              SecCodeCopyStaticCode(me, [], &mine) == errSecSuccess, let mine,
              SecCodeCopyDesignatedRequirement(mine, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCreateWithPath(app as CFURL, [], &theirs) == errSecSuccess, let theirs
        else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(theirs, flags, requirement) == errSecSuccess
    }

    private static func relaunch() {
        openAfterQuit(Bundle.main.bundleURL)
        NSApp.terminate(nil)
    }
}

/// The update row on the About & Help page.
struct UpdateRow: View {
    @ObservedObject var updater = Updater.shared

    var body: some View {
        switch updater.state {
        case .idle:
            Button("Check for Updates") { updater.check() }
        case .checking:
            HStack { ProgressView().controlSize(.small); Text("Checking for updates\u{2026}") }
        case .upToDate:
            HStack {
                Label("TouchSnap is up to date.", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.green)
                Button("Check Again") { updater.check() }
            }
        case .available(let offer):
            VStack(alignment: .leading, spacing: 8) {
                Label("TouchSnap \(offer.version) is available", systemImage: "arrow.down.circle.fill").font(.headline)
                if !offer.notes.isEmpty {
                    ScrollView { Text(offer.notes).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
                        .frame(maxHeight: 120)
                }
                HStack {
                    Button("Update and Restart") { updater.install(offer) }.keyboardShortcut(.defaultAction).mainButton()
                    Button("Release Notes") { NSWorkspace.shared.open(offer.page) }
                }
            }
        case .downloading(let fraction):
            ProgressView("Downloading\u{2026}", value: fraction)
        case .installing:
            HStack { ProgressView().controlSize(.small); Text("Installing. TouchSnap restarts by itself.") }
        case .failed(let why):
            VStack(alignment: .leading, spacing: 6) {
                Label(why, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.amber)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Try Again") { updater.check() }
                    Button("Open Release Page") {
                        NSWorkspace.shared.open(updater.failedPage ?? URL(string: "\(repoURL)/releases/latest")!)
                    }
                }
            }
        }
    }
}
