/// The tasks whose jobs one run has run. Touched only on the run's thread.
struct RunTasks {
    /// The root task's ID. Task IDs only grow, so a task with a smaller one
    /// was created before the run and is not the run's.
    private var rootID: UInt64?
    /// Every task whose jobs this run has run, so each is claimed once.
    private var seen: Set<UInt64> = []
    /// Those of them that the run takes for outside tasks.
    private var refused: Set<UInt64> = []
    /// Tasks first enqueued on the run's thread by an outside task, which the
    /// run had resumed. Most likely that task started them.
    private var startedByOutsideTasks: Set<UInt64> = []
    /// The tasks this run claimed in ``RunRegistry``, to forget at the end.
    private(set) var claimed: Set<UInt64> = []
    /// Each task's ordinal within the run, in first-seen order, for the trace.
    private var ordinals: [UInt64: Int] = [:]

    /// Claim a task for `scheduler` the first time it is seen. The first job a
    /// run drains is its root's, since the root's is the first enqueued.
    mutating func claim(_ id: UInt64, for scheduler: VirtualTimeScheduler) {
        guard seen.insert(id).inserted else { return }
        let floor = rootID ?? id
        rootID = floor
        let claim = RunRegistry.shared.claim(
            id, for: scheduler, createdSince: floor, startedByAnOutsideTask: startedByOutsideTasks.contains(id)
        )
        switch claim {
        case .claimed:
            claimed.insert(id)

        case .notTheRuns:
            refused.insert(id)

        case .ownedBy(let other):
            // The other run's work left it; this run's own did not. Blaming
            // this run too would depend on which of the other run's tasks
            // happened to reach this queue.
            other.noteEscape(.sharedWithAnotherRun)
        }
    }

    /// The task running on the run's thread enqueues `job`, uses the run's clock
    /// or asks for `MainActor`'s executor. If the run hasn't claimed it, see
    /// whose it is: by its token it may be the run's after all, and if it isn't
    /// the run's, neither is a task that it starts. Returns whether a task of the
    /// run's turned out to have been away.
    ///
    /// A task that hops or yields no longer counts as running when the hook is
    /// called, and shows nothing.
    mutating func learnFromRunningTask(enqueueing job: UnownedJob?, in scheduler: VirtualTimeScheduler) -> Bool {
        guard let running = TaskIdentity.ofCurrentTask(), !claimed.contains(running) else { return false }
        if scheduler.isRunningItsOwnTask {
            return confirm(running, for: scheduler)
        }
        if let id = job.flatMap(TaskIdentity.id(of:)), !seen.contains(id), isOutside(running, scheduler) {
            startedByOutsideTasks.insert(id)
        }
        return false
    }

    /// Whether `job`, sent to `MainActor` on the run's thread through the
    /// stand-in, is work of the run's that leaves it. The stand-in outlives the
    /// run that it was given to, so this may be the job of a task that this run
    /// only resumed. A job with no task is an `isolated deinit`'s. Nothing in the
    /// run can wait for it, so it is no work that the run has lost.
    func ownJob(_ job: UnownedJob, sentToMainActorIn scheduler: VirtualTimeScheduler) -> Bool {
        guard let id = TaskIdentity.id(of: job) else { return false }
        if isOutside(id, scheduler) { return false }
        // Either the task goes there itself, and none is running now, or the
        // running task has just started it.
        guard let running = TaskIdentity.ofCurrentTask() else { return true }
        return scheduler.isRunningItsOwnTask || claimed.contains(running)
    }

    /// Whether task `id` is known not to be a task of `scheduler`'s run.
    private func isOutside(_ id: UInt64, _ scheduler: VirtualTimeScheduler) -> Bool {
        if let rootID, id < rootID { return true }
        return startedByOutsideTasks.contains(id) || RunRegistry.shared.isOutside(id, of: scheduler)
    }

    /// Task `id` holds the run's token, so it is the run's own. If the run took
    /// it for an outside one, put that right. Returns whether it has been away:
    /// whether the hook first saw it come back from outside.
    private mutating func confirm(_ id: UInt64, for scheduler: VirtualTimeScheduler) -> Bool {
        guard refused.remove(id) != nil else { return false }
        startedByOutsideTasks.remove(id)
        seen.remove(id)
        claim(id, for: scheduler)
        return refused.contains(id)
    }

    mutating func ordinal(of id: UInt64) -> Int {
        if let known = ordinals[id] {
            return known
        }
        let next = ordinals.count
        ordinals[id] = next
        return next
    }
}
