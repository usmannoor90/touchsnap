import Foundation
import Security

/// A newer release the app can install.
public struct UpdateOffer: Equatable {
    public let version: String
    public let zip: URL
    public let notes: String
    public let page: URL
}

private func numbers(_ v: String) -> [Int]? {
    let parts = v.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").map { Int($0) }
    guard !parts.isEmpty, !parts.contains(nil) else { return nil }
    return parts.compactMap { $0 }
}

/// True when `a` is a later version than `b`. A version that isn't numbers
/// (like "dev") is never older or newer, so development builds don't update.
public func updateIsNewer(_ a: String, than b: String) -> Bool {
    guard let x = numbers(a), let y = numbers(b) else { return false }
    for i in 0..<max(x.count, y.count) {
        let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
        if l != r { return l > r }
    }
    return false
}

/// Whether the app may ask GitHub by itself now: only when switched on, and once a day.
/// `last` in the future (the clock was changed) counts by its distance, so checks don't stop.
public func updateCheckDue(daily: Bool, last: Date?, now: Date = Date()) -> Bool {
    daily && abs(now.timeIntervalSince(last ?? .distantPast)) >= 86400
}

/// Why GitHub's answer says neither "up to date" nor "here is an update".
public enum UpdateProblem: Error { case unreadable, nothingToInstall }

/// Reads GitHub's "latest release" answer: nil when it isn't newer. A newer one
/// without the app zip on GitHub over HTTPS throws, so it never reads as "up to date".
public func updateOffer(fromRelease json: Data, current: String, asset: String = "TouchSnap.zip") throws -> UpdateOffer? {
    struct Asset: Decodable { let name: String; let browser_download_url: URL }
    struct Release: Decodable { let tag_name: String; let body: String?; let html_url: URL; let assets: [Asset] }
    guard let r = try? JSONDecoder().decode(Release.self, from: json), numbers(r.tag_name) != nil else { throw UpdateProblem.unreadable }
    guard updateIsNewer(r.tag_name, than: current) else { return nil }
    guard let zip = r.assets.first(where: { $0.name == asset })?.browser_download_url,
          zip.scheme == "https", let host = zip.host,
          host == "github.com" || host.hasSuffix(".githubusercontent.com")
    else { throw UpdateProblem.nothingToInstall }
    let version = r.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
    return UpdateOffer(version: version, zip: zip, notes: r.body ?? "", page: r.html_url)
}

/// Everything a downloaded app must pass before it takes this one's place: nil, or what is wrong with it.
public func whyNotInstall(_ app: URL, id: String?, version: String, on macOS: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String? {
    guard let bundle = Bundle(url: app), bundle.bundleIdentifier == id,
          bundle.infoDictionary?["CFBundleShortVersionString"] as? String == version
    else { return "The download isn\u{2019}t TouchSnap \(version)." }
    // An app this macOS can't open must not replace one that works.
    if let needs = bundle.infoDictionary?["LSMinimumSystemVersion"] as? String,
       updateIsNewer(needs, than: "\(macOS.majorVersion).\(macOS.minorVersion).\(macOS.patchVersion)") {
        return "TouchSnap \(version) needs macOS \(needs) or later. This version keeps working."
    }
    guard signedLikeMe(app) else { return "The download isn\u{2019}t signed by TouchSnap, so it wasn\u{2019}t installed." }
    return nil
}

/// The new app must meet this copy's own signing requirement (same app id and
/// certificate). A development build signed ad hoc never matches, so it never updates.
public func signedLikeMe(_ app: URL) -> Bool {
    var me: SecCode?, mine: SecStaticCode?, requirement: SecRequirement?, theirs: SecStaticCode?
    guard SecCodeCopySelf([], &me) == errSecSuccess, let me,
          SecCodeCopyStaticCode(me, [], &mine) == errSecSuccess, let mine,
          SecCodeCopyDesignatedRequirement(mine, [], &requirement) == errSecSuccess, let requirement,
          SecStaticCodeCreateWithPath(app as CFURL, [], &theirs) == errSecSuccess, let theirs
    else { return false }
    let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
    return SecStaticCodeCheckValidity(theirs, flags, requirement) == errSecSuccess
}
