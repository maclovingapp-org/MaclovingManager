import AppKit
import Foundation

/// Downloads, installs and removes apps. Installs replace the old copy in place (the old bundle is deleted by the
/// swap, never renamed into the Trash), and removal moves the app to the Trash.
enum Installer {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: Find installed apps

    static let folders: [URL] = [
        URL(fileURLWithPath: "/Applications"),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
    ]

    /// Every app bundle at the top level of the Applications folders.
    static func scan() -> [InstalledApp] {
        folders.flatMap { folder -> [InstalledApp] in
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            return items.filter { $0.pathExtension == "app" }.compactMap { url in
                // Read Info.plist itself: Bundle(url:) caches bundles, so after an update it would still report
                // the old version and the app would look out of date forever.
                let plist = url.appendingPathComponent("Contents/Info.plist")
                guard let data = try? Data(contentsOf: plist),
                      let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                      let id = info["CFBundleIdentifier"] as? String
                else { return nil }
                let names = [info["CFBundleName"], info["CFBundleDisplayName"], url.deletingPathExtension().lastPathComponent]
                    .compactMap { ($0 as? String)?.lowercased() }
                return InstalledApp(
                    url: url,
                    bundleId: id,
                    version: info["CFBundleShortVersionString"] as? String ?? "",
                    names: Set(names)
                )
            }
        }
    }

    // MARK: Download

    /// One download with progress and cancellation. Signed download links point at storage on another host, so
    /// the device token is dropped on redirects to another host.
    private final class Download: NSObject, URLSessionDownloadDelegate {
        private let progress: (Int64, Int64) -> Void
        /// The size the catalog promises, or 0 when it doesn't say.
        private let size: Int64
        private var continuation: CheckedContinuation<URL, Error>?
        private var finished: URL?
        private var failure: Error?

        init(size: Int64, progress: @escaping (Int64, Int64) -> Void) {
            self.size = size
            self.progress = progress
        }

        func run(_ request: URLRequest) async throws -> URL {
            let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
            defer { session.finishTasksAndInvalidate() }
            let task = session.downloadTask(with: request)
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    self.continuation = continuation
                    task.resume()
                }
            } onCancel: {
                task.cancel()
            }
        }

        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) {
            var next = request
            if request.url?.host != task.originalRequest?.url?.host {
                next.setValue(nil, forHTTPHeaderField: "Authorization")
            }
            completionHandler(next)
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
            if size > 0, totalBytesWritten > size {
                // More than the release's size: stop before it fills the disk.
                failure = Failure(message: "The download isn't the size it should be.")
                downloadTask.cancel()
                return
            }
            progress(totalBytesWritten, totalBytesExpectedToWrite)
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
            // The file is deleted when this returns: move it somewhere of our own first.
            let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                let body = (try? Data(contentsOf: location)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                failure = Failure(message: body?["message"] as? String ?? "The download failed (\(status)).")
                return
            }
            if size > 0 {
                let received = (try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? NSNumber)?.int64Value
                guard received == size else {
                    failure = Failure(message: "The download isn't the size it should be.")
                    return
                }
            }
            do {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let name = downloadTask.response?.suggestedFilename ?? downloadTask.originalRequest?.url?.lastPathComponent ?? "download"
                // The name comes from the server: only ever a file inside our folder.
                let file = folder.appendingPathComponent((name as NSString).lastPathComponent)
                try FileManager.default.moveItem(at: location, to: file)
                finished = file
            } catch {
                failure = error
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let failure {
                continuation?.resume(throwing: failure)
            } else if let error {
                continuation?.resume(throwing: (error as? URLError)?.code == .cancelled ? CancellationError() : error)
            } else if let finished {
                continuation?.resume(returning: finished)
            } else {
                continuation?.resume(throwing: Failure(message: "The download failed."))
            }
            continuation = nil
        }
    }

    /// Downloads one release into a fresh temporary folder and returns the file, reporting bytes written and
    /// expected (−1 when the server doesn't say). Cancelling the task cancels the download.
    static func download(_ url: URL, size: Int64 = 0, progress: @escaping (Int64, Int64) -> Void = { _, _ in }) async throws -> URL {
        try await Download(size: size, progress: progress).run(URLRequest(url: url))
    }

    /// Whether an app with this bundle ID is running now.
    static func isRunning(_ bundleId: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).isEmpty
    }

    /// Bytes on disk for an app bundle (slow for big apps: call off the main thread).
    static func sizeOnDisk(_ url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys) else { return 0 }
        var total: Int64 = 0
        for case let item as URL in items {
            let values = try? item.resourceValues(forKeys: Set(keys))
            total += Int64(values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? 0)
        }
        return total
    }

    /// When the app was last opened, as Spotlight records it.
    static func lastOpened(_ url: URL) -> Date? {
        NSMetadataItem(url: url)?.value(forAttribute: "kMDItemLastUsedDate") as? Date
    }

    // MARK: Install

    /// Installs the app inside a downloaded DMG or ZIP, replacing `existing` if given (quitting it first, and
    /// opening it again if it was running). Returns where it went.
    ///
    /// The new copy is written next to its destination and checked there (`AppVerify`) before anything on this Mac
    /// changes: a bad download never quits or touches the app that's installed.
    static func install(_ file: URL, _ expected: AppVerify.Expected, replacing existing: InstalledApp?,
                        requirement: String = AppVerify.requirement(teams: AppVerify.trustedTeams)) async throws -> URL {
        let name = expected.name
        var keepsFile = false
        defer { if !keepsFile { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) } }
        let unpacked = file.deletingLastPathComponent().appendingPathComponent("unpacked")
        var mounted = false
        switch file.pathExtension.lowercased() {
        case "dmg":
            try run("/usr/bin/hdiutil", ["attach", file.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", unpacked.path])
            mounted = true
        case "zip":
            try run("/usr/bin/ditto", ["-x", "-k", file.path, unpacked.path])
        case "pkg":
            // Installer packages go through Apple's Installer, which asks the person itself. It reads the file after
            // this returns, so the file stays (macOS clears the temporary folder).
            let signature = (try? run("/usr/sbin/pkgutil", ["--check-signature", file.path])) ?? ""
            guard AppVerify.trustedTeams.contains(where: { signature.contains("Developer ID Installer: ") && signature.contains("(\($0))") }) else {
                throw Failure(message: "The download isn't signed by Macloving, so it wasn't opened.")
            }
            keepsFile = true
            NSWorkspace.shared.open(file)
            throw Failure(message: "\(name) opens in Installer to finish.")
        default:
            throw Failure(message: "Macloving sent a file this app can't install (\(file.lastPathComponent)).")
        }
        defer { if mounted { _ = try? run("/usr/bin/hdiutil", ["detach", unpacked.path, "-force"]) } }

        let items = try FileManager.default.contentsOfDirectory(at: unpacked, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard let app = items.first(where: { item in
            guard item.pathExtension == "app", let v = try? item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false }
            return v.isDirectory == true && v.isSymbolicLink != true
        }) else {
            throw Failure(message: "The download doesn't contain an app.")
        }

        // Copy next to the destination first, then swap, so a failed copy never leaves the person without the app.
        var destination = existing?.url ?? folders[0].appendingPathComponent(app.lastPathComponent)
        if existing == nil { try AppVerify.checkDestination(destination, name: name) }
        let staging: URL
        do {
            staging = try stage(app, nextTo: destination)
        } catch where existing == nil {
            // No write access to /Applications: use ~/Applications instead.
            try FileManager.default.createDirectory(at: folders[1], withIntermediateDirectories: true)
            destination = folders[1].appendingPathComponent(app.lastPathComponent)
            try AppVerify.checkDestination(destination, name: name)
            staging = try stage(app, nextTo: destination)
        }
        // Gone after the swap; still there if anything below fails.
        defer { try? FileManager.default.removeItem(at: staging) }
        try AppVerify.check(staging, expected, requirement: requirement)

        var wasRunning = false
        if let existing { wasRunning = try await quit(existing.bundleId, at: existing.url, name: name) }
        // Opens whichever copy is in place: the new one, or the old one if the swap failed.
        do { try AppReplace.replace(destination, with: staging) } catch {
            if wasRunning { await reopen(destination) }
            throw error
        }
        if wasRunning { await reopen(destination) }
        return destination
    }

    private static func reopen(_ app: URL) async {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try? await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    }

    private static func stage(_ app: URL, nextTo destination: URL) throws -> URL {
        let folder = destination.deletingLastPathComponent()
        let staging = folder.appendingPathComponent(AppReplace.stagingName())
        do {
            try run("/usr/bin/ditto", [app.path, staging.path])
        } catch {
            try? FileManager.default.removeItem(at: staging)
            throw Failure(message: "Couldn't write to \(folder.path).")
        }
        return staging
    }

    // MARK: Remove

    /// Quits the app if it's running and moves it to the Trash.
    static func remove(_ app: InstalledApp, name: String) async throws {
        try await quit(app.bundleId, at: app.url, name: name)
        try FileManager.default.trashItem(at: app.url, resultingItemURL: nil)
    }

    /// Asks a running app to quit and waits up to ten seconds (it may ask to save documents). Returns whether
    /// it was running.
    @discardableResult
    private static func quit(_ bundleId: String, at url: URL, name: String) async throws -> Bool {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).filter {
            AppReplace.isSameApp(runningBundleId: $0.bundleIdentifier, runningBundleURL: $0.bundleURL, bundleId: bundleId, bundleURL: url)
        }
        guard !running.isEmpty else { return false }
        running.forEach { $0.terminate() }
        for _ in 0..<40 {
            if running.allSatisfy(\.isTerminated) { return true }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        throw Failure(message: "\(name) is still open. Quit it and try again.")
    }

    // MARK: Tools

    @discardableResult
    private static func run(_ tool: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            throw Failure(message: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return text
    }
}
