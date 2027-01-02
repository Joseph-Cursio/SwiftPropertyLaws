@testable import PropertyLawAsync
import Testing

/// The bookkeeping that tells a run's tasks from outside ones, by ID alone.
struct OutsideTasksTests {
    @Test func theOldestTaskIsDroppedPastTheLimit() {
        var tasks = OutsideTasks()
        let limit = UInt64(OutsideTasks.limit)
        for id in 1 ... limit {
            tasks.insert(id)
        }
        tasks.insert(limit)
        #expect(tasks.count == OutsideTasks.limit)
        #expect(tasks.contains(1))
        for id in limit + 1 ... 2 * limit + 10 {
            tasks.insert(id)
        }
        #expect(tasks.count == OutsideTasks.limit)
        #expect(!tasks.contains(limit + 10))
        #expect(tasks.contains(limit + 11))
        #expect(tasks.contains(2 * limit + 10))
    }

    @Test func tasksOlderThanEveryLiveRunAreForgotten() {
        var tasks = OutsideTasks()
        for id: UInt64 in 1 ... 10 {
            tasks.insert(id)
        }
        tasks.prune(before: 4)
        #expect(tasks.count == 7)
        #expect(!tasks.contains(3))
        #expect(tasks.contains(4))
        tasks.prune(before: nil)
        #expect(tasks.count == 0) // swiftlint:disable:this empty_count
        tasks.insert(3)
        #expect(tasks.contains(3))
    }

    /// A run's tasks become outside tasks when it ends, for the sake of the
    /// runs still going on, and once the last has ended nothing is kept.
    @Test func aRunsTasksAreOutsideOnesOnceItHasEnded() {
        let registry = RunRegistry()
        let first = VirtualTimeScheduler()
        let second = VirtualTimeScheduler()
        registry.begin(first)
        registry.begin(second)
        #expect(isClaimed(registry.claim(10, for: second, createdSince: 10)))
        #expect(isClaimed(registry.claim(20, for: first, createdSince: 20)))
        #expect(isClaimed(registry.claim(21, for: first, createdSince: 20)))
        #expect(!isClaimed(registry.claim(19, for: first, createdSince: 20)), "older than the root")

        registry.forget([20, 21], of: first)
        #expect(registry.outsideCount == 2)
        #expect(!isClaimed(registry.claim(21, for: second, createdSince: 10)))

        registry.forget([10], of: second)
        #expect(registry.outsideCount == 0)
    }

    /// A run that has begun but hasn't got a root yet may still need to know
    /// every outside task.
    @Test func nothingIsForgottenWhileARunHasNoRootYet() {
        let registry = RunRegistry()
        let first = VirtualTimeScheduler()
        let second = VirtualTimeScheduler()
        registry.begin(first)
        #expect(isClaimed(registry.claim(20, for: first, createdSince: 20)))
        registry.begin(second)
        registry.forget([20], of: first)
        #expect(registry.outsideCount == 1)
        registry.forget([], of: second)
        #expect(registry.outsideCount == 0)
    }

    private func isClaimed(_ claim: RunRegistry.Claim) -> Bool {
        if case .claimed = claim { true } else { false }
    }
}
