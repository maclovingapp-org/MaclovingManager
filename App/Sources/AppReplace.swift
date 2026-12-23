import Foundation

/// The two decisions the installer must get exactly right, kept free of AppKit so tests can run them.
enum AppReplace {
    /// Swaps `staging` into `destination` in one step. The old bundle is deleted by the swap, never renamed
    /// or left in the Trash: a renamed copy with the same bundle ID makes System Settings list the app under
    /// the wrong name and drop its Accessibility and Screen Recording grants. The destination keeps its path.
    static func replace(_ destination: URL, with staging: URL) throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: staging, backupItemName: nil, options: [])
        } else {
            try fileManager.moveItem(at: staging, to: destination)
        }
    }

    /// Whether a running process is the installed app: the exact bundle ID and the exact bundle path. Never
    /// the process name, which a Debug build or another app can share.
    static func isSameApp(runningBundleId: String?, runningBundleURL: URL?, bundleId: String, bundleURL: URL) -> Bool {
        guard runningBundleId == bundleId, let runningBundleURL else { return false }
        return runningBundleURL.resolvingSymlinksInPath().standardizedFileURL.path
            == bundleURL.resolvingSymlinksInPath().standardizedFileURL.path
    }
}
