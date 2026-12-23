import Foundation
import Testing

@Suite struct ReplacingAnApp {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func bundle(_ url: URL, marker: String) throws {
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        try marker.write(to: url.appendingPathComponent("Contents/marker"), atomically: true, encoding: .utf8)
    }

    @Test func swapsInPlaceAndLeavesNothingBehind() throws {
        let dir = try folder(); defer { try? FileManager.default.removeItem(at: dir) }
        let destination = dir.appendingPathComponent("Menubar Zero.app")
        let staging = dir.appendingPathComponent(".new.app")
        try bundle(destination, marker: "old"); try bundle(staging, marker: "new")
        try AppReplace.replace(destination, with: staging)
        let text = try String(contentsOf: destination.appendingPathComponent("Contents/marker"), encoding: .utf8)
        #expect(text == "new")
        // Only the app remains: no renamed or timestamped old copy next to it.
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["Menubar Zero.app"])
    }

    @Test func installsFreshWhenNothingIsThere() throws {
        let dir = try folder(); defer { try? FileManager.default.removeItem(at: dir) }
        let destination = dir.appendingPathComponent("New.app")
        let staging = dir.appendingPathComponent(".new.app")
        try bundle(staging, marker: "new")
        try AppReplace.replace(destination, with: staging)
        #expect(FileManager.default.fileExists(atPath: destination.appendingPathComponent("Contents/marker").path))
        #expect(!FileManager.default.fileExists(atPath: staging.path))
    }
}

@Suite struct MatchingRunningApps {
    let url = URL(fileURLWithPath: "/Applications/Menubar Zero.app")

    @Test func matchesExactIdAndPath() {
        #expect(AppReplace.isSameApp(runningBundleId: "com.macloving.menubarzero", runningBundleURL: url,
                                     bundleId: "com.macloving.menubarzero", bundleURL: url))
    }
    @Test func ignoresDebugBuildWithSameName() {
        let debug = URL(fileURLWithPath: "/Users/x/Build/Debug/Menubar Zero.app")
        #expect(!AppReplace.isSameApp(runningBundleId: "com.macloving.menubarzero.debug", runningBundleURL: debug,
                                      bundleId: "com.macloving.menubarzero", bundleURL: url))
    }
    @Test func ignoresSameIdFromAnotherPath() {
        let other = URL(fileURLWithPath: "/Users/x/Build/Debug/Menubar Zero.app")
        #expect(!AppReplace.isSameApp(runningBundleId: "com.macloving.menubarzero", runningBundleURL: other,
                                      bundleId: "com.macloving.menubarzero", bundleURL: url))
    }
    @Test func ignoresMissingInfo() {
        #expect(!AppReplace.isSameApp(runningBundleId: nil, runningBundleURL: nil, bundleId: "a", bundleURL: url))
    }
}
