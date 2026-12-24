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

    static let stagingPrefix = ".macloving-staging-"
    static func stagingName() -> String { "\(stagingPrefix)\(UUID().uuidString).app" }

    /// Removes half-installed copies left hidden in `folder` when Macloving or the Mac stopped during an install.
    /// Only copies that haven't changed for an hour, and only its own: by name, or (from 3.3 and earlier, which used
    /// a bare UUID) by name and a Macloving bundle ID.
    static func removeLeftovers(in folder: URL, olderThan age: TimeInterval = 3600, now: Date = Date()) {
        let fileManager = FileManager.default
        for name in (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? [] where name.hasPrefix(".") && name.hasSuffix(".app") {
            let item = folder.appendingPathComponent(name)
            if !name.hasPrefix(stagingPrefix) {
                guard UUID(uuidString: String(name.dropFirst().dropLast(4))) != nil,
                      let data = try? Data(contentsOf: item.appendingPathComponent("Contents/Info.plist")),
                      let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                      (info["CFBundleIdentifier"] as? String)?.lowercased().hasPrefix("com.macloving.") == true else { continue }
            }
            // The change time: a copy keeps the modification date of the app it was made from.
            var status = stat()
            guard lstat(item.path, &status) == 0, status.st_mode & S_IFMT == S_IFDIR,
                  now.timeIntervalSince1970 - TimeInterval(status.st_ctimespec.tv_sec) >= age else { continue }
            try? fileManager.removeItem(at: item)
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
