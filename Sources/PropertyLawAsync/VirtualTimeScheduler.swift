import PropertyLawKit

/// The single-threaded executor behind ``runInVirtualTime(horizon:_:)``.
///
/// Every job a run creates reaches this queue one of two ways: a task the
/// run's own code spawns goes to the global executor, where
/// `GlobalEnqueueHook` diverts it here because it was enqueued from this
/// scheduler's thread; and anything it later resumes is enqueued from that
/// same thread, so it is diverted too. Jobs from every other thread pass
/// through untouched.
///
/// **Hops.** Jobs run under this scheduler's own executor identity, so a task
/// hopping back to the generic executor after an `await` is paused and comes
/// back through the hook. Under ``ThreadingModel/splitAtHops`` it joins the
/// queue, a deliberate stand-in for a parallel thread; under
/// ``ThreadingModel/singleThreaded`` it runs next, with no draw (``divert(_:)``).
/// Not the generic identity: from there `Task.yield()` escapes the hook (PRD,
/// "Hops as scheduling points").
final class VirtualTimeScheduler: SerialExecutor, @unchecked Sendable {
    /// How long a run waits in real time for work from outside: before it says
    /// that it is deadlocked, and, once its body has returned, for the tasks
    /// the body left behind. Work that takes longer to come back is not seen.
    static let defaultGraceWindow: Duration = .milliseconds(100)

    private let queue: JobQueue<UnownedJob>
    private let stepLimit: Int
    private let graceWindow: Duration
    /// What the runs of one check may wait for tasks left behind, if this run
    /// belongs to one.
    private let leftoverAllowance: LeftoverAllowance?
    let evidence = EscapeEvidence()
    /// Asked by the task that waits for the run, if that one can be cancelled.
    private let cancellation: RunCancellation?
    // Touched only on the run's own thread, and by ``begin(hook:_:)`` before
    // that one exists.
    private var steps: StepBudget
    private var tasks = RunTasks()
    /// `nil` once every task of the run has finished (``RunMembership``).
    weak var unfinished: RunToken?
    /// Where the run records the order it ran its jobs in, if anyone asked.
    private let trace: ScheduleTrace?
    /// Where the run says what it left behind, if anyone asked.
    private let report: RunReport?
    /// ``ThreadingModel/singleThreaded``, and how it tells a hop (``divert(_:)``).
    /// The last two are touched only on the run's thread: the job running now, and the task that hopped out of it.
    private let hopsAreFree: Bool
    private let onlyTasksHop: Bool
    private var runningJob: UInt?
    private var hoppedBack: UnownedJob?

    init(
        order: JobOrder = .fifo,
        threading: ThreadingModel = .splitAtHops,
        onlyTasksHop: Bool = false,
        stepLimit: Int = StepBudget.defaultDriveLimit,
        graceWindow: Duration = VirtualTimeScheduler.defaultGraceWindow,
        leftoverAllowance: LeftoverAllowance? = nil,
        cancellation: RunCancellation? = nil,
        trace: ScheduleTrace? = nil,
        report: RunReport? = nil
    ) {
        queue = JobQueue(order: order)
        hopsAreFree = threading == .singleThreaded
        self.onlyTasksHop = onlyTasksHop
        self.stepLimit = stepLimit
        steps = StepBudget(drive: stepLimit)
        self.graceWindow = graceWindow
        self.leftoverAllowance = leftoverAllowance
        self.cancellation = cancellation
        self.trace = trace
        self.report = report
    }

    /// A job for this executor. From a thread outside the run, it is work
    /// coming back from wherever it escaped to.
    func enqueue(_ job: consuming ExecutorJob) {
        let unowned = UnownedJob(job)
        if Self.current !== self {
            evidence.record(.taskResumedFromOutside)
        }
        schedule(unowned)
    }

    func schedule(_ job: UnownedJob) {
        queue.append(job)
    }

    /// A job the global enqueue hook diverted from the run's own thread. Under
    /// ``ThreadingModel/singleThreaded``, the running job enqueued from inside
    /// itself is a task hopping back to the generic executor, the only switch
    /// that reaches the global hook as the task itself: it runs next.
    ///
    /// An actor's processing job belongs to no task and is freed as it starts, so
    /// the actor's next one can have its address and be taken for a hop. Whether
    /// it does depends on what other threads allocate. With `onlyTasksHop` that
    /// can't happen. The laws go without, because it changes what a seed stored
    /// for `.singleThreaded` replays.
    func divert(_ job: UnownedJob) {
        noteRunningTask(enqueueing: job)
        guard hopsAreFree, hoppedBack == nil, unsafeBitCast(job, to: UInt.self) == runningJob,
              !onlyTasksHop || TaskIdentity.id(of: job) != nil
        else {
            schedule(job)
            return
        }
        hoppedBack = job
    }

    /// The task running on this thread enqueues `job`, uses the run's clock or
    /// asks for `MainActor`'s executor, which may show whose it is, and that it
    /// has been away.
    func noteRunningTask(enqueueing job: UnownedJob? = nil) {
        if tasks.learnFromRunningTask(enqueueing: job, in: self) {
            evidence.record(.taskResumedFromOutside)
        }
    }

    func asUnownedSerialExecutor() -> UnownedSerialExecutor {
        UnownedSerialExecutor(ordinary: self)
    }

    /// A job of a task of this run, enqueued from another thread: back from
    /// wherever it escaped to. Run it here, and report the escape.
    func takeBack(_ job: UnownedJob) {
        evidence.record(.taskResumedFromOutside)
        schedule(job)
    }

    /// On the run's thread, `job` was sent to `MainActor` through the stand-in.
    func noteTripToMainActor(of job: UnownedJob) {
        if tasks.ownJob(job, sentToMainActorIn: self) {
            evidence.record(.wentToMainActor)
        }
    }

    func noteEscape(_ kind: EscapeEvidence.Kind) {
        evidence.record(kind)
    }

    /// The body tried to start a run of its own and was refused.
    func noteNestedRun() {
        report?.markNestedRun()
    }

    /// Run a started run to its end on the calling thread, which this scheduler
    /// owns for the duration.
    func finish<Value: Sendable>(_ started: StartedRun<Value>, horizon: Duration?) -> Result<Value, Error> {
        defer { started.hook.release() }
        Self.current = self
        // Cleared before returning, so the caller's continuation — resumed
        // from this thread once this is done — is not diverted into a queue
        // nobody will drain again.
        defer { Self.current = nil }
        let result = drive(started, horizon: horizon)
        // From here a task of this run enqueued from another thread goes to
        // the runtime. One handed back before the registry forgot it is still
        // queued; run it rather than strand it.
        RunRegistry.shared.forget(tasks.claimed, of: self)
        _ = drain(.final)
        return result
    }

    private func drive<Value: Sendable>(_ started: StartedRun<Value>, horizon: Duration?) -> Result<Value, Error> {
        let (root, timeline) = (started.root, started.timeline)
        let failure: VirtualTimeError
        while true {
            let end = drain(.drive)
            if isCancelled {
                trace?.markVerdict()
                windUp(root, timeline)
                return .failure(CancellationError())
            }
            if end == .stoppedAtLimit {
                // Escaped work can keep in-run code spinning while it waits;
                // the escape is the cause, as it is for any other verdict.
                failure = evidence.kind.map { .escaped(at: timeline.now.offset, evidence: $0) }
                    ?? .stepLimitExceeded(steps: stepLimit)
                break
            }
            // An empty queue is the moment `settle()` waits for: resume its
            // callers and run what they do next before anything else is
            // decided, so time moves only once they block again.
            if timeline.resumeSettled() {
                continue
            }
            // The result before the evidence: a body finishing on another
            // thread records its evidence first, so a result read here comes
            // with any evidence it carries.
            let finished = started.outcome.result
            if let kind = evidence.kind {
                failure = .escaped(at: timeline.now.offset, evidence: kind)
                break
            }
            if let result = finished {
                return finish(with: result, root, timeline)
            }
            if let stuck = advanceTime(horizon: horizon, hook: started.hook, timeline: timeline) {
                failure = stuck
                break
            }
        }
        trace?.markVerdict()
        windUp(root, timeline)
        if case .escaped = failure {
            // The verdict stands. This gives the work that left the time to
            // come back and finish, so it doesn't outlive the run.
            _ = awaitLeftovers(timeline)
        }
        return .failure(failure)
    }

    /// The body is done, but a task it started may not be. Wake one asleep on
    /// the run's clock, rather than leave it parked on a clock nobody will
    /// advance again, and wait a moment for the others: one that left the run
    /// makes `result` an escape.
    private func finish<Value: Sendable>(
        with result: Result<Value, Error>,
        _ root: Task<Void, Never>,
        _ timeline: VirtualTimeline
    ) -> Result<Value, Error> {
        trace?.markVerdict()
        let leftATask = unfinished != nil
        tearDown(root, timeline)
        if let kind = awaitLeftovers(timeline, leftATask: leftATask) {
            return .failure(VirtualTimeError.escaped(at: timeline.now.offset, evidence: kind))
        }
        report?.record(leftATaskUnfinished: unfinished != nil)
        return result
    }

    /// Wait for the tasks still unfinished after teardown, and say whether any
    /// of them left the run. A task that is away shows itself by coming back
    /// or by finishing elsewhere. One parked in the run does neither, and
    /// neither does one that stays away for longer, so this waits at most the
    /// grace window, and no more than the check's allowance has left. A wait
    /// up to the first sign of an escape is free: an operator that escapes is run
    /// many times over while its counterexample shrinks, and the check's later
    /// laws must still see it escape. Waiting on after that only lets the work
    /// finish in its run, so it comes out of an allowance of its own.
    /// A run with nothing unfinished waits for nothing.
    ///
    /// - Parameter leftATask: whether a task was unfinished when the body
    ///   returned. If none is now, and teardown woke none, it finished on
    ///   another thread.
    private func awaitLeftovers(_ timeline: VirtualTimeline, leftATask: Bool = false) -> EscapeEvidence.Kind? {
        let allowance = leftoverAllowance ?? LeftoverAllowance(graceWindow)
        let giveUp = ContinuousClock.now + graceWindow
        let looked = allowance.wait(.forASign, until: giveUp) { evidence.kind == nil && runLeftovers(timeline) }
        if leftATask, unfinished == nil {
            evidence.record(.taskFinishedOutside)
        }
        if evidence.kind == nil {
            allowance.spend(looked, .forASign)
        } else {
            let waitedOn = allowance.wait(.afterAnEscape, until: giveUp) { runLeftovers(timeline) }
            allowance.spend(waitedOn, .afterAnEscape)
        }
        return evidence.kind
    }

    /// Run what has come back, unless nothing is left to wait for.
    private func runLeftovers(_ timeline: VirtualTimeline) -> Bool {
        guard unfinished != nil, steps.left(for: .leftovers) > 0 else { return false }
        _ = drainAndSettle(timeline, .leftovers)
        _ = wakeSleepers(timeline)
        return true
    }

    /// Nothing in the run can go on: wake the earliest sleeper, or say why the
    /// run cannot go on. `nil` means go round the loop again.
    private func advanceTime(
        horizon: Duration?,
        hook: GlobalEnqueueHook,
        timeline: VirtualTimeline
    ) -> VirtualTimeError? {
        guard hook.isIntact else { return .foreignHookInstalled }
        guard let next = timeline.earliestDeadline else {
            // Only work outside the run can change anything now. Give it the
            // grace window to come back before calling this a deadlock.
            let goesOn = evidence.appears(within: graceWindow) { isCancelled }
            return goesOn ? nil : .deadlock(stuckAt: timeline.now.offset, waited: graceWindow)
        }
        if let horizon, next.offset > horizon {
            return .horizonExceeded(horizon: horizon, nextDeadline: next.offset)
        }
        timeline.fireEarliest()
        return nil
    }

    /// Run every queued job, and every job those enqueue, until none remain or
    /// `phase`'s allowance runs out. A job that ends on the last step with the
    /// queue empty still settles. Outside the last drain, claim each job's task
    /// first, so the task is recognised if it ever comes back from another
    /// thread, and add the job to the trace (``record(_:in:)``). Each job runs
    /// under the identity the threading model asks for (see the type's
    /// documentation).
    private func drain(_ phase: StepBudget.Phase) -> StepBudget.DrainEnd {
        while steps.left(for: phase) > 0, !(phase == .drive && isCancelled), let pick = nextPick() {
            steps.spend(on: phase)
            if phase != .final {
                record(pick, in: phase)
            }
            runningJob = hopsAreFree ? unsafeBitCast(pick.job, to: UInt.self) : nil
            pick.job.runSynchronously(on: asUnownedSerialExecutor())
            runningJob = nil
        }
        // Decided by why the loop ended, not by a second look at the queue: a
        // job handed back from another thread just after `next()` came back
        // empty is the caller's next round's, not a spent allowance.
        return steps.left(for: phase) == 0 && (hoppedBack != nil || !queue.isEmpty) ? .stoppedAtLimit : .settled
    }

    /// A task that just hopped back, as a step with no choice and no draw;
    /// otherwise the queue's pick.
    private func nextPick() -> JobQueue<UnownedJob>.Pick? {
        if let job = hoppedBack {
            hoppedBack = nil
            return JobQueue<UnownedJob>.Pick(job: job, pending: 1, picked: 0)
        }
        return queue.next()
    }

    /// What to note of a job before it runs. After the verdict it runs because
    /// teardown woke something, so what happens from then on is excused. A job
    /// run while waiting for leftovers stays out of the trace: when one
    /// arrives depends on real time.
    private func record(_ pick: JobQueue<UnownedJob>.Pick, in phase: StepBudget.Phase) {
        let id = TaskIdentity.id(of: pick.job)
        if let id {
            tasks.claim(id, for: self)
        }
        if phase != .drive {
            evidence.excuseTheRest()
        }
        guard phase != .leftovers else { return }
        let ordinal = id.map { tasks.ordinal(of: $0) }
        trace?.record(ScheduleTrace.Step(pending: pick.pending, picked: pick.picked, task: ordinal))
    }

    private var isCancelled: Bool { cancellation?.isRequested == true }

    /// End a run whose body isn't done, by force.
    private func windUp(_ root: Task<Void, Never>, _ timeline: VirtualTimeline) {
        report?.markWindingUp()
        tearDown(root, timeline)
    }

    /// End a run so that none of it outlives the scheduler: cancel the body
    /// (a no-op once it has returned), wake every sleeper with
    /// `CancellationError`, and let the tasks run out. Bounded in rounds,
    /// because a task that ignores cancellation and sleeps again would keep it
    /// going, and in steps (``StepBudget/teardownLimit``), because one that
    /// re-enqueues itself would too. A sleeper left after the rounds is leaked; jobs left
    /// when the steps run out are abandoned, apart from what the last drain's
    /// own allowance runs, and an actor one of them held stays unusable.
    private func tearDown(_ root: Task<Void, Never>, _ timeline: VirtualTimeline) {
        root.cancel()
        for _ in 0 ..< 8 {
            guard drainAndSettle(timeline) == .settled, wakeSleepers(timeline) else { return }
        }
        _ = drainAndSettle(timeline)
    }

    /// Wake every sleeper before its time. Returns whether there was one. A run
    /// that reports what it left behind cancels their tasks too, so that a loop on
    /// the clock can end. The laws don't ask, and their sleepers are only woken.
    private func wakeSleepers(_ timeline: VirtualTimeline) -> Bool {
        guard timeline.pendingSleeperCount > 0 else { return false }
        report?.markWindingUp()
        timeline.cancelAll(andTheirTasks: report != nil)
        return true
    }

    /// Drain, resuming `settle()` callers each time the queue empties, so a
    /// task that settles while being torn down is not left parked forever.
    /// Bounded like teardown itself; stops at once when its steps run out.
    private func drainAndSettle(
        _ timeline: VirtualTimeline,
        _ phase: StepBudget.Phase = .teardown
    ) -> StepBudget.DrainEnd {
        for _ in 0 ..< 8 {
            guard drain(phase) == .settled else { return .stoppedAtLimit }
            guard timeline.resumeSettled() else { return .settled }
        }
        return drain(phase)
    }
}
