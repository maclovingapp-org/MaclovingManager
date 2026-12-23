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
        private var continuation: CheckedContinuation<URL, Error>?
        private var finished: URL?
        private var failure: Error?

        init(progress: @escaping (Int64, Int64) -> Void) {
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
            do {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let name = downloadTask.response?.suggestedFilename ?? downloadTask.originalRequest?.url?.lastPathComponent ?? "download"
                let file = folder.appendingPathComponent(name)
                try FileManager.default.moveItem(at: location, to: file)
                finished = file
            } catch {
                failure = error
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let error {
                continuation?.resume(throwing: (error as? URLError)?.code == .cancelled ? CancellationError() : error)
            } else if let finished {
                continuation?.resume(returning: finished)
            } else {
                continuation?.resume(throwing: failure ?? Failure(message: "The download failed."))
            }
            continuation = nil
        }
    }

    /// Downloads one release into a fresh temporary folder and returns the file, reporting bytes written and
    /// expected (−1 when the server doesn't say). Cancelling the task cancels the download.
    static func download(_ url: URL, progress: @escaping (Int64, Int64) -> Void = { _, _ in }) async throws -> URL {
        try await Download(progress: progress).run(URLRequest(url: url))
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
    /// opening the new copy again if it was running). Returns where it went.
    static func install(_ file: URL, name: String, replacing existing: InstalledApp?) async throws -> URL {
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let unpacked = file.deletingLastPathComponent().appendingPathComponent("unpacked")
        var mounted = false
        switch file.pathExtension.lowercased() {
        case "dmg":
            try run("/usr/bin/hdiutil", ["attach", file.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", unpacked.path])
            mounted = true
        case "zip":
            try run("/usr/bin/ditto", ["-x", "-k", file.path, unpacked.path])
        case "pkg":
            // Installer packages go through Apple's Installer, which asks the person itself.
            NSWorkspace.shared.open(file)
            throw Failure(message: "\(name) opens in Installer to finish.")
        default:
            throw Failure(message: "Macloving sent a file this app can't install (\(file.lastPathComponent)).")
        }
        defer { if mounted { _ = try? run("/usr/bin/hdiutil", ["detach", unpacked.path, "-force"]) } }

        let items = try FileManager.default.contentsOfDirectory(at: unpacked, includingPropertiesForKeys: nil)
        guard let app = items.first(where: { $0.pathExtension == "app" }) else {
            throw Failure(message: "The download doesn't contain an app.")
        }

        var wasRunning = false
        if let existing { wasRunning = try await quit(existing.bundleId, at: existing.url, name: name) }
        // Copy next to the destination first, then swap, so a failed copy never leaves the person without the app.
        let destination = existing?.url ?? folders[0].appendingPathComponent(app.lastPathComponent)
        let placed: URL
        do {
            placed = try place(app, at: destination)
        } catch where existing == nil {
            // No write access to /Applications: use ~/Applications instead.
            try FileManager.default.createDirectory(at: folders[1], withIntermediateDirectories: true)
            placed = try place(app, at: folders[1].appendingPathComponent(app.lastPathComponent))
        }
        if wasRunning {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: placed, configuration: configuration)
        }
        return placed
    }

    private static func place(_ app: URL, at destination: URL) throws -> URL {
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).app")
        do {
            try run("/usr/bin/ditto", [app.path, staging.path])
        } catch {
            try? FileManager.default.removeItem(at: staging)
            throw Failure(message: "Couldn't write to \(destination.deletingLastPathComponent().path).")
        }
        try AppReplace.replace(destination, with: staging)
        return destination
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
