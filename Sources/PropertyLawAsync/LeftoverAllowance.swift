import Foundation

/// How much real time the runs of one check may spend, all together, waiting
/// for tasks their bodies left behind.
///
/// A run can't tell a task that is parked for good from one that is away, so
/// it waits out the whole grace window for either. An operator that leaves a
/// task parked in every trial would cost that in every trial: 100 ms each,
/// for hundreds of trials. With one allowance for the check it costs about a
/// second. Once it is spent, work left behind by a later trial is missed. A wait
/// that finds an escape takes nothing from it, or the first law to fail would
/// leave nothing for the others while it shrinks its counterexample.
///
/// A run that knows of an escape waits on, for the work to finish in the run
/// and not after it. Each step of the shrinking does that again, so it has an
/// allowance too, of the same size. Once that is spent, the work may outlive its
/// run, but no verdict changes.
final class LeftoverAllowance: @unchecked Sendable {
    /// What a run waits for, each with an allowance of its own.
    enum Purpose {
        case forASign, afterAnEscape
    }

    /// The allowance of the check being run in this task's scope, if any. A
    /// run outside a check has none, and waits its grace window in full.
    @TaskLocal static var current: LeftoverAllowance?

    private let lock = NSLock()
    private let total: Duration
    private var spent: [Purpose: Duration] = [:]
    private var counted: [Purpose: Int] = [:]

    init(_ total: Duration = .seconds(1)) {
        self.total = total
    }

    func remaining(_ purpose: Purpose) -> Duration {
        lock.lock()
        defer { lock.unlock() }
        return max(.zero, total - spent[purpose, default: .zero])
    }

    /// How many runs took something from the allowance, for the tests.
    func waits(_ purpose: Purpose) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return counted[purpose, default: 0]
    }

    /// Call `goesOn` every millisecond until it says no, `giveUp` comes or what
    /// remains for `purpose` has passed. Returns how long that took, and leaves
    /// it to the caller to ``spend(_:_:)`` it.
    func wait(_ purpose: Purpose, until giveUp: ContinuousClock.Instant, while goesOn: () -> Bool) -> Duration {
        let start = ContinuousClock.now
        let end = min(giveUp, start + remaining(purpose))
        var waited = Duration.zero
        while start + waited < end, goesOn() {
            Thread.sleep(forTimeInterval: 0.001)
            waited = ContinuousClock.now - start
        }
        return waited
    }

    /// A wait of no length is none.
    func spend(_ duration: Duration, _ purpose: Purpose) {
        guard duration > .zero else { return }
        lock.lock()
        spent[purpose, default: .zero] += duration
        counted[purpose, default: 0] += 1
        lock.unlock()
    }
}
