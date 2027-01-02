import Foundation

/// Which live run each task belongs to, by task ID, for every run in the
/// process.
///
/// A task that escaped its run comes back by being enqueued from a thread
/// outside the run, where `VirtualTimeScheduler.current` is `nil`. The hook
/// asks this registry whose task it is, and hands it back to that run, which
/// then reports the escape. A run claims each task the first time one of its
/// jobs runs, and forgets them all when it ends.
///
/// A run claims only tasks it created. A job runs on a run's thread whenever
/// it is enqueued from there, including the job of an outside task the run
/// resumes; claiming that task would turn its own later trip to Dispatch
/// into an escape of the run. Three rules keep outside tasks out:
/// - Task IDs only grow, so a task created before the run's root has a
///   smaller ID.
/// - The hook sees the first enqueue of every task that starts on the global
///   executor. One first enqueued from outside every run, while a run is live,
///   is remembered as an outside task (``OutsideTasks``). So is a task left
///   behind by a run that has ended, which a later run may resume.
/// - One first enqueued on the run's thread by an outside task, or by a task of
///   another live run, is that task's (``RunTasks``).
///
/// The last two can take a task of the run for an outside one: it starts in an
/// actor's job or with `Task.immediate`, unseen, and the hook first meets it on
/// its way back from Dispatch, say. Such a task holds the run's token
/// (``RunMembership``). That can be read only while it is running, so it shows
/// when the task enqueues another one, here or in the run, uses the run's clock
/// or asks for `MainActor`'s executor (``RunTasks``). Not when it hops or yields:
/// the runtime then enqueues it as no task's doing. One that does none of these
/// stays an outside task.
///
/// What still slips through is an outside task created after the root whose
/// first enqueue the hook doesn't see, because it starts isolated to a default
/// actor, where the job is the actor's and carries no task ID, or with
/// `Task.immediate`, where there is none. If the run is the first to enqueue it,
/// it looks like a detached task of the run's own.
///
/// Runs can be concurrent and a foreign thread has no scheduler of its own,
/// so this is one locked table for the process. While no run is live it is
/// empty.
final class RunRegistry: @unchecked Sendable {
    static let shared = RunRegistry()

    /// What a run's claim on a task came to.
    enum Claim {
        case claimed
        /// The task is older than the run's root, or known to come from
        /// outside the run.
        case notTheRuns
        /// Another live run already owns the task, so the two runs share it.
        case ownedBy(VirtualTimeScheduler)
    }

    private let lock = NSLock()
    private var owners: [UInt64: VirtualTimeScheduler] = [:]
    /// Each live run's root task ID, or 0 until the run knows it.
    private var floors: [ObjectIdentifier: UInt64] = [:]
    private var outside = OutsideTasks()

    /// How many outside tasks are remembered, for the tests.
    var outsideCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return outside.count
    }

    /// Start watching for outside tasks on behalf of `scheduler`. Called
    /// before its root task exists, so no task newer than the root is missed.
    func begin(_ scheduler: VirtualTimeScheduler) {
        lock.lock()
        floors[ObjectIdentifier(scheduler)] = 0
        lock.unlock()
    }

    /// Claim task `id` for `scheduler`, whose root task's ID is `floor`.
    /// The first live run to claim a task keeps it. The run itself may know
    /// that an outside task started this one.
    func claim(
        _ id: UInt64,
        for scheduler: VirtualTimeScheduler,
        createdSince floor: UInt64,
        startedByAnOutsideTask: Bool = false
    ) -> Claim {
        lock.lock()
        defer { lock.unlock() }
        floors[ObjectIdentifier(scheduler)] = floor
        if let owner = owners[id], owner !== scheduler {
            return .ownedBy(owner)
        }
        guard id >= floor, !startedByAnOutsideTask, !outside.contains(id) else { return .notTheRuns }
        owners[id] = scheduler
        return .claimed
    }

    /// Whether task `id` is known not to be a task of `scheduler`'s run: it comes
    /// from outside every live run, or another one has claimed it.
    func isOutside(_ id: UInt64, of scheduler: VirtualTimeScheduler) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let owner = owners[id] { return owner !== scheduler }
        return outside.contains(id)
    }

    /// Hand `job` back to the run that owns its task, if one is live, and
    /// say whether it did. Done under the lock, so a run that is forgetting
    /// its tasks either gets the job before it drains for the last time or
    /// never sees it. A task no run owns is remembered as an outside one.
    ///
    /// The task that enqueues `job` may itself be a run's, by its token. It is
    /// running on this thread, which is no run's, so it has left.
    func returnToOwner(_ job: UnownedJob) -> Bool {
        let enqueuersRun = RunMembership.token?.run
        lock.lock()
        defer { lock.unlock() }
        guard !floors.isEmpty else { return false }
        let id = TaskIdentity.id(of: job)
        if let owner = id.flatMap({ owners[$0] }) {
            owner.takeBack(job)
            return true
        }
        if let enqueuersRun, floors[ObjectIdentifier(enqueuersRun)] != nil {
            enqueuersRun.noteEscape(.taskResumedFromOutside)
        }
        if let id {
            outside.insert(id)
        }
        return false
    }

    /// End `scheduler`'s run, which claimed `ids`. What is left of them
    /// belongs to no run from here on, not even to one that resumes it.
    func forget(_ ids: Set<UInt64>, of scheduler: VirtualTimeScheduler) {
        lock.lock()
        for id in ids where owners[id] === scheduler {
            owners[id] = nil
            outside.insert(id)
        }
        floors[ObjectIdentifier(scheduler)] = nil
        outside.prune(before: floors.values.min())
        lock.unlock()
    }
}
