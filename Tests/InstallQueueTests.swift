import Foundation
import Testing

@MainActor @Suite(.timeLimit(.minutes(1))) struct InstallQueueTests {
    /// Stands in for the installer: each app runs until the test ends it, or until it's cancelled.
    @MainActor final class Installs {
        var started: [String] = []
        var cancelled: [String] = []
        var active: Set<String> = []
        var most = 0
        var idle = 0

        func run(_ slug: String) async {
            started.append(slug)
            active.insert(slug)
            most = max(most, active.count)
            while active.contains(slug) {
                if Task.isCancelled { cancelled.append(slug); active.remove(slug) }
                await Task.yield()
            }
        }
    }

    private func make(limit: Int = InstallQueue.limit) -> (InstallQueue, Installs) {
        let installs = Installs()
        return (InstallQueue(limit: limit, work: { await installs.run($0) }, whenIdle: { installs.idle += 1 }), installs)
    }

    private func until(_ condition: () -> Bool) async {
        while !condition() && !Task.isCancelled { await Task.yield() }
    }

    private func settle() async { for _ in 0..<50 { await Task.yield() } }

    @Test func runsThreeAtOnceAndKeepsTheRestInOrder() async {
        let (queue, installs) = make()
        ["a", "b", "c", "d", "e"].forEach(queue.add)
        await until { installs.active.count == 3 }
        await settle()
        #expect(installs.active == ["a", "b", "c"])
        #expect(queue.waiting == ["d", "e"])

        // The middle one ends first: the next starts without waiting for the others.
        installs.active.remove("b")
        await until { installs.started.count == 4 }
        #expect(installs.active == ["a", "c", "d"])
        #expect(queue.waiting == ["e"])

        installs.active.removeAll()
        await until { installs.started.count == 5 }
        installs.active.removeAll()
        await until { queue.isIdle }
        #expect(installs.started.sorted() == ["a", "b", "c", "d", "e"])
        #expect(installs.most == 3)
        #expect(installs.idle == 1)
    }

    @Test func stoppingOneLeavesTheOthersAndFreesItsPlace() async {
        let (queue, installs) = make()
        ["a", "b", "c", "d"].forEach(queue.add)
        await until { installs.active.count == 3 }
        queue.stop("a")
        await until { installs.started.contains("d") }
        #expect(installs.cancelled == ["a"])
        #expect(installs.active == ["b", "c", "d"])
        installs.active.removeAll()
        await until { queue.isIdle }
    }

    @Test func aWaitingAppCanBeRemovedBeforeItStarts() async {
        let (queue, installs) = make(limit: 1)
        ["a", "b", "c"].forEach(queue.add)
        await until { installs.active == ["a"] }
        #expect(queue.removeWaiting("b"))
        #expect(!queue.removeWaiting("a"))
        installs.active.removeAll()
        await until { installs.active == ["c"] }
        installs.active.removeAll()
        await until { queue.isIdle }
        #expect(installs.started == ["a", "c"])
    }

    @Test func theSameAppNeverRunsTwice() async {
        let (queue, installs) = make()
        ["a", "a"].forEach(queue.add)
        await until { installs.active == ["a"] }
        queue.add("a")
        await settle()
        #expect(installs.started == ["a"])
        #expect(queue.waiting.isEmpty)
        installs.active.removeAll()
        await until { queue.isIdle }
        // Once it has ended it can be added again.
        queue.add("a")
        await until { installs.started == ["a", "a"] }
        installs.active.removeAll()
        await until { queue.isIdle }
    }
}
