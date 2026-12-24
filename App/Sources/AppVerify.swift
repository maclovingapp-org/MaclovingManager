import Foundation
import Security

/// Decides whether a downloaded app may be put in the Applications folder. Every check reads the copy that is about to
/// be swapped in, not the disk image it came from, so what was checked is what gets installed.
enum AppVerify {
    struct Refusal: LocalizedError, Equatable {
        let message: String
        var errorDescription: String? { message }
    }

    /// The Apple Developer team that signs every Macloving app. The team that signed this copy of Macloving counts
    /// too, so a release signed by a new team can install that team's apps.
    static let team = "YOURTEAMID"
    static let trustedTeams: Set<String> = Set([team, signingTeam(of: Bundle.main.bundleURL)].compactMap { $0 })

    /// The owner's retired personal team. It only identifies old copies already on this Mac, so they can be replaced
    /// or removed; a download signed by it is refused.
    static let formerTeam = "OLDTEAMID"

    /// What the catalog says the download is.
    struct Expected {
        let slug: String
        let name: String
        let version: String
        /// The version being replaced, if any.
        var installedVersion: String?
    }

    /// `com.macloving.<slug>`; this app is the one exception.
    static func bundleId(slug: String) -> String {
        slug == "macloving-manager" ? "com.macloving.manager" : "com.macloving.\(slug)"
    }

    /// Signed with a Developer ID certificate of one of `teams`, all the way to Apple's root.
    static func requirement(teams: Set<String>) -> String {
        let anyTeam = teams.filter { $0.count == 10 && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } }.sorted()
            .map { "certificate leaf[subject.OU] = \"\($0)\"" }.joined(separator: " or ")
        return "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists"
            + " and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and (\(anyTeam))"
    }

    /// Throws unless `app` is the expected Macloving app: right signer, nothing altered since it was signed, right
    /// bundle ID, not older than promised or than the copy it replaces, and able to run on this macOS.
    static func check(_ app: URL, _ expected: Expected, requirement: String = requirement(teams: trustedTeams),
                      macOS: String = currentMacOS) throws {
        try checkSignature(app, name: expected.name, requirement: requirement)
        guard let info = info(of: app), let id = info["CFBundleIdentifier"] as? String,
              id.lowercased() == bundleId(slug: expected.slug).lowercased()
        else { throw Refusal(message: "The download isn't \(expected.name), so it wasn't installed.") }
        let version = info["CFBundleShortVersionString"] as? String ?? ""
        if version.isOlderVersion(than: expected.version) || expected.installedVersion.map(version.isOlderVersion(than:)) == true {
            throw Refusal(message: "The download is an older version (\(version)), so it wasn't installed.")
        }
        if let needed = info["LSMinimumSystemVersion"] as? String, macOS.isOlderVersion(than: needed) {
            throw Refusal(message: "Version \(version) needs macOS \(needed) or later.")
        }
    }

    static func checkSignature(_ app: URL, name: String, requirement: String) throws {
        let refusal = Refusal(message: "The download isn't signed by Macloving or was changed on the way, so it wasn't installed.")
        var code: SecStaticCode?
        var rule: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(requirement as CFString, [], &rule) == errSecSuccess, let rule else { throw refusal }
        // Every architecture and everything nested inside (frameworks, helpers), with all sealed resources.
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSRestrictSymlinks)
        guard SecStaticCodeCheckValidity(code, flags, rule) == errSecSuccess else { throw refusal }
    }

    /// The team that signed the bundle, from its signature (nil when unsigned or ad hoc).
    static func signingTeam(of bundle: URL) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var details: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &details) == errSecSuccess else { return nil }
        return (details as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }

    static func info(of bundle: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    static var currentMacOS: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    // MARK: Which app on this Mac is which

    /// Whether an app on this Mac is a Macloving one: a Macloving bundle ID, or (for copies from before an app moved to
    /// Macloving) the owner's signature. A name proves nothing: other developers have apps with the same names.
    static func isOurs(_ app: InstalledApp, signingTeam: (URL) -> String? = signingTeam(of:)) -> Bool {
        app.bundleId.lowercased().hasPrefix("com.macloving.") || signingTeam(app.url).map { trustedTeams.contains($0) || $0 == formerTeam } == true
    }

    /// The copy of a catalog app on this Mac: by bundle ID, else by name among the apps that are ours.
    static func installedCopy(slug: String, name: String, in installed: [InstalledApp], isOurs: (InstalledApp) -> Bool) -> InstalledApp? {
        let id = bundleId(slug: slug).lowercased(), name = name.lowercased()
        return installed.first { $0.bundleId.lowercased() == id }
            ?? installed.first { $0.names.contains(name) && !$0.bundleId.lowercased().hasPrefix("com.macloving.") && isOurs($0) }
    }

    /// Throws if something that isn't a Macloving app is at the place a new install would take.
    static func checkDestination(_ destination: URL, name: String, signingTeam: (URL) -> String? = signingTeam(of:)) throws {
        // lstat: a dangling link counts as something, too.
        guard (try? FileManager.default.attributesOfItem(atPath: destination.path)) != nil else { return }
        let id = info(of: destination)?["CFBundleIdentifier"] as? String ?? ""
        let there = InstalledApp(url: destination, bundleId: id, version: "", names: [])
        guard isOurs(there, signingTeam: signingTeam) else {
            throw Refusal(message: "Another app called \(destination.deletingPathExtension().lastPathComponent) is already in "
                + "\(destination.deletingLastPathComponent().path). Rename or remove it to install \(name) from Macloving.")
        }
    }
}

/// Automatic updates that failed, so the same release isn't downloaded again every time an app quits.
struct AutoUpdateBackoff {
    let wait: TimeInterval
    private var failed: [String: (release: String, at: Date)] = [:]

    init(wait: TimeInterval) { self.wait = wait }

    func allows(_ slug: String, release: String, now: Date = Date()) -> Bool {
        guard let last = failed[slug], last.release == release else { return true }
        return now.timeIntervalSince(last.at) >= wait
    }

    mutating func failed(_ slug: String, release: String, now: Date = Date()) { failed[slug] = (release, now) }
    mutating func succeeded(_ slug: String) { failed[slug] = nil }
}
