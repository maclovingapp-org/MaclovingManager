import Foundation
import Testing

/// Installs into temporary folders only, with small ad-hoc signed apps built here.
@Suite struct VerifyingADownload {
    final class Folder {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("macloving-tests-\(UUID().uuidString)").resolvingSymlinksInPath()
        init() { try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        deinit { try? FileManager.default.removeItem(at: url) }
    }

    @discardableResult
    static func run(_ tool: String, _ arguments: [String]) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool); p.arguments = arguments
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        return p.terminationStatus
    }

    static func app(_ url: URL, id: String = "com.macloving.demo", version: String = "2.0.0", needs: String = "26.0", sign: Bool = true) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        try fm.createDirectory(at: url.appendingPathComponent("Contents/Resources"), withIntermediateDirectories: true)
        try fm.copyItem(atPath: "/usr/bin/true", toPath: url.appendingPathComponent("Contents/MacOS/demo").path)
        try Data("data".utf8).write(to: url.appendingPathComponent("Contents/Resources/data.txt"))
        let info: [String: Any] = ["CFBundleExecutable": "demo", "CFBundleIdentifier": id, "CFBundlePackageType": "APPL",
                                   "CFBundleShortVersionString": version, "LSMinimumSystemVersion": needs, "CFBundleName": "Demo"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: url.appendingPathComponent("Contents/Info.plist"))
        if sign { #expect(try run("/usr/bin/codesign", ["-f", "-s", "-", url.path]) == 0) }
    }

    /// Stands in for the Developer ID rule, which a test can't sign for.
    let adHoc = "identifier \"com.macloving.demo\""
    let demo = AppVerify.Expected(slug: "demo", name: "Demo", version: "2.0.0", installedVersion: "1.0.0")

    private func version(_ app: URL) -> String? { AppVerify.info(of: app)?["CFBundleShortVersionString"] as? String }

    private func dmg(_ folder: Folder, _ build: (URL) throws -> Void) throws -> URL {
        let contents = folder.url.appendingPathComponent("contents-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try build(contents.appendingPathComponent("Demo.app"))
        let download = folder.url.appendingPathComponent("download-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: download, withIntermediateDirectories: true)
        let file = download.appendingPathComponent("Demo.dmg")
        #expect(try Self.run("/usr/bin/hdiutil", ["create", "-quiet", "-srcfolder", contents.path, "-format", "UDZO", file.path]) == 0)
        return file
    }

    @Test func onlyAppsSignedByMaclovingPass() throws {
        let f = Folder(), app = f.url.appendingPathComponent("Demo.app")
        try Self.app(app)
        // Ad hoc: right name, right ID, not our signature.
        #expect(throws: AppVerify.Refusal.self) { try AppVerify.check(app, demo) }
        try AppVerify.check(app, demo, requirement: adHoc)
        let unsigned = f.url.appendingPathComponent("Unsigned.app")
        try Self.app(unsigned, sign: false)
        #expect(throws: AppVerify.Refusal.self) { try AppVerify.check(unsigned, demo, requirement: adHoc) }
        // Apple's own signature isn't ours either.
        #expect(throws: AppVerify.Refusal.self) {
            try AppVerify.checkSignature(URL(fileURLWithPath: "/System/Applications/Calculator.app"), name: "Demo",
                                         requirement: AppVerify.requirement(teams: AppVerify.trustedTeams))
        }
    }

    @Test func anythingChangedAfterSigningIsRefused() throws {
        let f = Folder()
        for change in ["Contents/Resources/data.txt", "Contents/Resources/extra.txt", "Contents/Info.plist"] {
            let app = f.url.appendingPathComponent("\(UUID().uuidString).app")
            try Self.app(app)
            let file = app.appendingPathComponent(change)
            try ((try? Data(contentsOf: file)) ?? Data() + Data("\n ".utf8) + Data("x".utf8)).write(to: file)
            if change != "Contents/Resources/extra.txt" {
                let h = try FileHandle(forWritingTo: file); try h.seekToEnd(); try h.write(contentsOf: Data("\n".utf8)); try h.close()
            }
            #expect(throws: AppVerify.Refusal.self, "\(change)") { try AppVerify.check(app, demo, requirement: adHoc) }
        }
    }

    @Test func anotherAppAnOldVersionOrANewerMacOSIsRefused() throws {
        let f = Folder()
        let app = f.url.appendingPathComponent("Demo.app")
        try Self.app(app, version: "1.5.0", needs: "26.4")
        let other = AppVerify.Expected(slug: "pluck", name: "Pluck", version: "1.0.0")
        #expect(throws: AppVerify.Refusal.self) { try AppVerify.check(app, other, requirement: adHoc, macOS: "26.4") }
        // An old, properly signed release served as the new one.
        #expect(throws: AppVerify.Refusal.self) { try AppVerify.check(app, demo, requirement: adHoc, macOS: "26.4") }
        let downgrade = AppVerify.Expected(slug: "demo", name: "Demo", version: "1.5.0", installedVersion: "1.6.0")
        #expect(throws: AppVerify.Refusal.self) { try AppVerify.check(app, downgrade, requirement: adHoc, macOS: "26.4") }
        let right = AppVerify.Expected(slug: "demo", name: "Demo", version: "1.5.0", installedVersion: "1.4.9")
        try AppVerify.check(app, right, requirement: adHoc, macOS: "26.4")
        #expect(throws: AppVerify.Refusal.self) { try AppVerify.check(app, right, requirement: adHoc, macOS: "26.3.9") }
    }

    /// The whole path, from a disk image to the swap.
    @Test func aGoodDownloadReplacesTheAppAndABadOneLeavesItAlone() async throws {
        let f = Folder()
        let applications = f.url.appendingPathComponent("Applications")
        try FileManager.default.createDirectory(at: applications, withIntermediateDirectories: true)
        let installed = applications.appendingPathComponent("Demo.app")
        try Self.app(installed, version: "1.0.0")
        let copy = InstalledApp(url: installed, bundleId: "com.macloving.demo", version: "1.0.0", names: ["demo"])

        // Ad hoc signed, judged by the real rule: refused, and the installed app is untouched.
        let forged = try dmg(f) { try Self.app($0) }
        await #expect(throws: AppVerify.Refusal.self) { _ = try await Installer.install(forged, demo, replacing: copy) }
        #expect(version(installed) == "1.0.0")
        #expect(try FileManager.default.contentsOfDirectory(atPath: applications.path) == ["Demo.app"])

        // The app in the image is a link to something else on the Mac: not an app to install.
        let link = try dmg(f) { try FileManager.default.createSymbolicLink(at: $0, withDestinationURL: installed) }
        await #expect(throws: Installer.Failure.self) { _ = try await Installer.install(link, demo, replacing: copy, requirement: adHoc) }

        let good = try dmg(f) { try Self.app($0) }
        let placed = try await Installer.install(good, demo, replacing: copy, requirement: adHoc)
        #expect(placed == installed && version(installed) == "2.0.0")
        #expect(try FileManager.default.contentsOfDirectory(atPath: applications.path) == ["Demo.app"])
        #expect(!FileManager.default.fileExists(atPath: good.deletingLastPathComponent().path))
    }

    @Test func aDamagedImageIsRefused() async throws {
        let f = Folder()
        let installed = f.url.appendingPathComponent("Demo.app")
        try Self.app(installed, version: "1.0.0")
        let copy = InstalledApp(url: installed, bundleId: "com.macloving.demo", version: "1.0.0", names: ["demo"])
        let file = try dmg(f) { try Self.app($0) }
        let data = try Data(contentsOf: file)
        try data.prefix(data.count / 2).write(to: file)
        await #expect(throws: (any Error).self) { _ = try await Installer.install(file, demo, replacing: copy, requirement: adHoc) }
        #expect(version(installed) == "1.0.0")
    }

    /// A real Macloving app on this Mac, copied to a temporary folder, passes the real rule, and fails once changed.
    @Test func aReleasedAppPassesTheRealRule() throws {
        let released = Installer.scan().filter { $0.bundleId.lowercased().hasPrefix("com.macloving.") && AppVerify.signingTeam(of: $0.url) == AppVerify.team }
        guard let app = released.min(by: { Installer.sizeOnDisk($0.url) < Installer.sizeOnDisk($1.url) }) else { return }
        let f = Folder(), copy = f.url.appendingPathComponent("Copy.app")
        #expect(try Self.run("/usr/bin/ditto", [app.url.path, copy.path]) == 0)
        let slug = String(app.bundleId.dropFirst("com.macloving.".count)).lowercased()
        let expected = AppVerify.Expected(slug: slug == "manager" ? "macloving-manager" : slug, name: "App", version: app.version, installedVersion: app.version)
        try AppVerify.check(copy, expected)
        let plist = copy.appendingPathComponent("Contents/Info.plist")
        try (Data(contentsOf: plist) + Data("\n".utf8)).write(to: plist)
        #expect(throws: AppVerify.Refusal.self) { try AppVerify.check(copy, expected) }
    }
}

@Suite struct RecognisingInstalledApps {
    private func app(_ id: String, _ name: String, _ version: String = "1.0") -> InstalledApp {
        InstalledApp(url: URL(fileURLWithPath: "/nowhere/\(name).app"), bundleId: id, version: version, names: [name.lowercased()])
    }

    /// "Insomnia" and "Quitter" are also other developers' apps: they must never be updated over or removed.
    @Test func anotherDevelopersAppWithTheSameNameIsNotOurs() {
        let theirs = app("com.insomnia.app", "Insomnia", "0.9")
        #expect(!AppVerify.isOurs(theirs, signingTeam: { _ in "FX44YY62GV" }))
        #expect(!AppVerify.isOurs(theirs, signingTeam: { _ in nil }))
        #expect(AppVerify.isOurs(theirs, signingTeam: { _ in AppVerify.team }))
        // The retired team identifies an old copy, but its signature isn't accepted on a download.
        #expect(AppVerify.isOurs(theirs, signingTeam: { _ in AppVerify.formerTeam }))
        #expect(!AppVerify.requirement(teams: AppVerify.trustedTeams).contains(AppVerify.formerTeam))
        let found = AppVerify.installedCopy(slug: "insomnia", name: "Insomnia", in: [theirs]) { AppVerify.isOurs($0, signingTeam: { _ in "FX44YY62GV" }) }
        #expect(found == nil)
        let legacy = app("app.typio.Typio", "Typio")
        #expect(AppVerify.installedCopy(slug: "typio", name: "Typio", in: [legacy]) { _ in true } == legacy)
        // The Macloving copy wins over one found by name, in any letter case.
        let current = app("com.macloving.Notlet", "Notlet")
        #expect(AppVerify.installedCopy(slug: "notlet", name: "Notlet", in: [app("x.y", "Notlet"), current]) { _ in true } == current)
    }

    @Test func aNewInstallNeverOverwritesSomeoneElsesApp() throws {
        let f = VerifyingADownload.Folder()
        let place = f.url.appendingPathComponent("Insomnia.app")
        try AppVerify.checkDestination(place, name: "Insomnia")
        try VerifyingADownload.app(place, id: "com.insomnia.app")
        #expect(throws: AppVerify.Refusal.self) { try AppVerify.checkDestination(place, name: "Insomnia") }
        try AppVerify.checkDestination(place, name: "Insomnia", signingTeam: { _ in AppVerify.team })
    }

    @Test func leftoversFromACutOffInstallAreRemoved() throws {
        let f = VerifyingADownload.Folder(), fm = FileManager.default
        let mine = f.url.appendingPathComponent(AppReplace.stagingName())
        let old = f.url.appendingPathComponent(".\(UUID().uuidString).app"), foreign = f.url.appendingPathComponent(".\(UUID().uuidString).app")
        let real = f.url.appendingPathComponent("Demo.app")
        try fm.createDirectory(at: mine, withIntermediateDirectories: true)
        try VerifyingADownload.app(old, sign: false)
        try VerifyingADownload.app(foreign, id: "com.example.other", sign: false)
        try VerifyingADownload.app(real, sign: false)
        AppReplace.removeLeftovers(in: f.url)
        #expect(fm.fileExists(atPath: mine.path) && fm.fileExists(atPath: old.path)) // may still be in use
        AppReplace.removeLeftovers(in: f.url, now: Date().addingTimeInterval(7200))
        #expect(!fm.fileExists(atPath: mine.path) && !fm.fileExists(atPath: old.path))
        #expect(fm.fileExists(atPath: foreign.path) && fm.fileExists(atPath: real.path))
    }

    @Test func aFailedAutomaticUpdateWaitsBeforeTryingAgain() {
        var backoff = AutoUpdateBackoff(wait: 100)
        let now = Date()
        #expect(backoff.allows("a", release: "1", now: now))
        backoff.failed("a", release: "1", now: now)
        #expect(!backoff.allows("a", release: "1", now: now.addingTimeInterval(99)))
        #expect(backoff.allows("a", release: "1", now: now.addingTimeInterval(100)))
        #expect(backoff.allows("a", release: "2", now: now))
        #expect(backoff.allows("b", release: "1", now: now))
    }

    @Test func releasesForANewerMacOSAreRecognised() {
        let release = CatalogApp.Release(id: "1", version: "2.1.2", sizeBytes: 1, minMacOS: "27.0", publishedAt: nil)
        #expect(!release.runs(on: "26.4.1"))
        #expect(release.runs(on: "27.0.0"))
        #expect(release.runs(on: "27.3"))
    }
}
