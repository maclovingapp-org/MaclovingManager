import Foundation

/// Runs app installs side by side, up to a limit. The rest wait in the order they were added, and the next one starts
/// as soon as any running one ends.
@MainActor
final class InstallQueue {
    /// How many apps download and install at once.
    nonisolated static let limit = 3

    private(set) var waiting: [String] = []
    private var running: [String: Task<Void, Never>] = [:]
    private let limit: Int
    private let work: @MainActor (String) async -> Void
    private let whenIdle: @MainActor () -> Void

    /// `work` installs one app; its task is cancelled by `stop`. `whenIdle` is called each time the last app ends.
    init(limit: Int = InstallQueue.limit, work: @escaping @MainActor (String) async -> Void,
         whenIdle: @escaping @MainActor () -> Void = {}) {
        self.limit = limit
        self.work = work
        self.whenIdle = whenIdle
    }

    var isIdle: Bool { running.isEmpty && waiting.isEmpty }

    /// An app that's already waiting or running isn't added twice: two installs must never write to the same place.
    func add(_ slug: String) {
        guard running[slug] == nil, !waiting.contains(slug) else { return }
        waiting.append(slug)
        startNext()
    }

    /// Drops an app that hasn't started. Returns false if it isn't waiting.
    func removeWaiting(_ slug: String) -> Bool {
        guard let index = waiting.firstIndex(of: slug) else { return false }
        waiting.remove(at: index)
        return true
    }

    /// Cancels a running app's task. Its place goes to the next app once the task has ended.
    func stop(_ slug: String) {
        running[slug]?.cancel()
    }

    private func startNext() {
        while running.count < limit, !waiting.isEmpty {
            let slug = waiting.removeFirst()
            running[slug] = Task {
                await work(slug)
                running[slug] = nil
                startNext()
                if isIdle { whenIdle() }
            }
        }
    }
}
