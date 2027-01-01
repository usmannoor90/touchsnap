import Foundation
import Testing
@testable import TapwiseCore

struct UpdateTests {
    private func release(tag: String = "v2.3.0", asset: String = "TouchSnap.zip",
                         url: String = "https://github.com/usmannoor90/touchsnap/releases/download/v2.3.0/TouchSnap.zip") -> Data {
        Data("""
        {"tag_name":"\(tag)","body":"### Added\\n- In-app updates","html_url":"https://github.com/usmannoor90/touchsnap/releases/tag/\(tag)",
         "assets":[{"name":"notes.txt","browser_download_url":"https://github.com/x/notes.txt"},
                   {"name":"\(asset)","browser_download_url":"\(url)"}]}
        """.utf8)
    }

    @Test func comparesVersionsByNumberNotText() {
        #expect(updateIsNewer("2.10.0", than: "2.9.1"))
        #expect(updateIsNewer("2.3", than: "2.2.9"))
        #expect(updateIsNewer("v3.0.0", than: "2.9.9"))
        #expect(!updateIsNewer("2.2.0", than: "2.2.0"))
        #expect(!updateIsNewer("2.1.9", than: "2.2.0"))
        #expect(!updateIsNewer("2.3.0", than: "dev"), "a development build never updates itself")
        #expect(!updateIsNewer("garbage", than: "2.2.0"))
    }

    @Test func offersANewerReleaseWithItsZip() throws {
        let offer = try #require(try updateOffer(fromRelease: release(), current: "2.2.0"))
        #expect(offer.version == "2.3.0")
        #expect(offer.zip.absoluteString.hasSuffix("/v2.3.0/TouchSnap.zip"))
        #expect(offer.notes.contains("In-app updates"))
        #expect(offer.page.absoluteString.hasSuffix("/tag/v2.3.0"))
    }

    @Test func noOfferWhenUpToDate() throws {
        #expect(try updateOffer(fromRelease: release(), current: "2.3.0") == nil)
        #expect(try updateOffer(fromRelease: release(asset: "Other.zip"), current: "2.3.0") == nil)
    }

    @Test func unusableAnswersAreNotUpToDate() {
        #expect(throws: UpdateProblem.nothingToInstall) { try updateOffer(fromRelease: release(asset: "Other.zip"), current: "2.2.0") }
        #expect(throws: UpdateProblem.unreadable) { try updateOffer(fromRelease: Data("not json".utf8), current: "2.2.0") }
        #expect(throws: UpdateProblem.unreadable) { try updateOffer(fromRelease: release(tag: "nightly"), current: "2.2.0") }
    }

    @Test func checksByItselfOnlyWhenOnAndOnceADay() {
        let now = Date()
        #expect(updateCheckDue(daily: true, last: nil, now: now), "never checked")
        #expect(updateCheckDue(daily: true, last: now - 86400, now: now))
        #expect(!updateCheckDue(daily: true, last: now - 3600, now: now))
        #expect(!updateCheckDue(daily: false, last: nil, now: now), "switched off: never")
        #expect(!updateCheckDue(daily: false, last: now - 864000, now: now), "switched off: never")
        #expect(updateCheckDue(daily: true, last: now + 864000, now: now), "a clock set back doesn't stop checks")
    }

    @Test func downloadsOnlyOverHTTPSFromGitHub() throws {
        for url in ["http://github.com/a/TouchSnap.zip", "https://evil.example/TouchSnap.zip"] {
            #expect(throws: UpdateProblem.nothingToInstall) { try updateOffer(fromRelease: release(url: url), current: "2.2.0") }
        }
        #expect(try updateOffer(fromRelease: release(url: "https://objects.githubusercontent.com/x/TouchSnap.zip"), current: "2.2.0") != nil)
    }

    /// The one check between a download and installing it.
    /// Only refusals: whether the test runner passes its own check depends on the Mac's developer tools.
    @Test func onlyAppsSignedLikeThisOneAreInstalled() {
        #expect(!signedLikeMe(URL(fileURLWithPath: "/System/Applications/Calculator.app")), "Apple's signature, another app")
        #expect(!signedLikeMe(URL(fileURLWithPath: "/etc/hosts")), "not signed at all")
    }

    /// Calculator stands in for a download whose name and version are right, but not its signature.
    @Test func aDownloadIsCheckedBeforeItIsInstalled() throws {
        let app = URL(fileURLWithPath: "/System/Applications/Calculator.app"), id = "com.apple.calculator"
        let version = try #require(Bundle(url: app)?.infoDictionary?["CFBundleShortVersionString"] as? String)
        #expect(whyNotInstall(app, id: id, version: version)?.contains("signed by TouchSnap") == true)
        #expect(whyNotInstall(app, id: id, version: version, on: .init(majorVersion: 10, minorVersion: 9, patchVersion: 5))?.contains("needs macOS") == true, "this Mac is too old")
        #expect(whyNotInstall(app, id: id, version: "0.0")?.contains("TouchSnap 0.0") == true, "another version")
        #expect(whyNotInstall(app, id: "io.github.usmannoor90.Tapwise", version: version)?.contains("TouchSnap \(version)") == true, "another app")
        #expect(whyNotInstall(URL(fileURLWithPath: "/etc/hosts"), id: id, version: version) != nil, "no app at all")
    }
}
