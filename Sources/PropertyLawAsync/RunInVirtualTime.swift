import Foundation
import PropertyLawKit

/// Run `body` against a ``VirtualClock`` on a private single-threaded
/// scheduler, and return what it returned.
///
/// Virtual time is only deterministic if time moves when — and only when —
/// every task is blocked. Nothing in Swift concurrency reports that, so a
/// clock driven from outside has to guess, and `TestClock` guesses by
/// yielding a fixed number of times. The scheduler removes the guess: every
/// job of the run executes on one thread it drains itself, so an empty queue
/// *is* quiescence. Only then does it wake the earliest sleeper.
///
/// A run cannot hang on scheduling. With the queue empty, the body unfinished
/// and nobody asleep, every task is waiting on something no task in the run
/// will do. The run then waits `graceWindow` of real
/// time for work from outside, and if none comes it reports
/// ``VirtualTimeError/deadlock(stuckAt:waited:)`` rather than wait any longer. A
/// run that takes `stepLimit` jobs in all without reaching a verdict, because
/// a task re-enqueues itself forever or settles in a loop, ends with
/// ``VirtualTimeError/stepLimitExceeded(steps:)``; the most any real-operator
/// trial has taken is a few hundred. A single job that never suspends is still
/// beyond what the scheduler can stop: it never hands the thread back.
///
/// **Order.** Under ``JobOrder/fifo`` jobs run in the order they were
/// enqueued. Under ``JobOrder/seeded(_:)`` each choice among two or more
/// pending jobs is drawn from the seed (``JobQueue`` has the exact rule), so
/// one seed is one interleaving, the same every time, provided nothing
/// outside the run adds jobs and the code under test does not iterate a
/// `Dictionary` or `Set` in an order that matters. Sleepers always wake at
/// quiescence, earliest deadline first and equal deadlines in the order they
/// went to sleep. `trace` records the order the jobs ran in.
///
/// **Context.** The body runs in a task of its own, created by the calling one.
/// So it has the caller's task-local values, `Test.current` among them, and an
/// expectation that fails inside counts against the right test. Its priority is
/// always `.medium`, as the order of jobs depends on it.
///
/// **Hops.** Every job runs under the scheduler's own executor identity, so a
/// hop back to the generic executor after an `await` pauses the task. Under
/// ``ThreadingModel/splitAtHops`` the rest joins the queue as a new job: a
/// scheduling point the real runtime does not make, standing in for a
/// parallel thread acting there. Under ``ThreadingModel/singleThreaded`` the
/// task runs on at once, so such hops are free. See ``ThreadingModel``.
///
/// **Contract.** Every job of the run must be created or resumed from inside
/// the run. A real `Task.sleep`, `MainActor`, an actor on a custom executor,
/// real I/O and callbacks from other threads take work out of the scheduler,
/// and `Task.yield()` usually does once its task has called an actor, also in a
/// plain function, until the task next waits for something. When that work shows
/// itself, the run ends with ``VirtualTimeError/escaped(at:evidence:)``,
/// whatever the body returned, because virtual time may have moved while the
/// work was away. ``EscapeEvidence/Kind`` lists the signs. A task sent to
/// `MainActor` shows as it leaves, where the runtime tells of it
/// (``MainActorDoor``). Anything else shows when it comes back.
///
/// **Leftovers.** The body can return while tasks it started are unfinished.
/// The run first wakes those asleep on its clock. If some are still unfinished
/// (``RunMembership``), it waits up to `graceWindow` for them, and a task that
/// comes back or finishes elsewhere makes the run an escape. A run with
/// nothing unfinished does not wait. The runs of one law check wait about a
/// second in all for tasks that turn out to be parked, and another for the tasks
/// still unfinished once an escape is known (``LeftoverAllowance``).
/// Nothing counts as an escape any more once teardown has woken a sleeper early
/// and run its job, because whatever follows may be teardown's doing.
///
/// A task is the run's once one of its jobs has run in the run's queue, if it
/// was created after the run's root task and is not known to come from outside,
/// or if it shows the run's token (see ``RunRegistry``).
///
/// What is not seen:
/// - work that stays away past the grace window. If the body waits for it, the
///   run is a deadlock, and its message says that it may be an escape. If not,
///   the body's result stands. A parked task looks exactly the same;
/// - a `Task.detached` that is away when the body returns. It doesn't inherit
///   the run's token, so nothing tells that it is unfinished;
/// - a task whose last stop is an actor on a custom executor, if it ends there
///   while the body is still going on. It doesn't come back;
/// - a task that starts isolated to an actor or with `Task.immediate`, where the
///   hook doesn't see it, then leaves, and has finished when the body returns. It
///   is seen if it starts or resumes another task after it left, uses the run's
///   clock or asks for `MainActor`'s executor;
/// - work left behind by a body that also left a task asleep on the run's clock,
///   unless it shows before teardown wakes that one;
/// - an `isolated deinit` that runs on `MainActor` because the run let go of the
///   last reference. No task goes there, and the code under test can't wait for
///   it, so it is left out on purpose;
/// - the later trips of an outside task that the run resumes. That is not the
///   run's own work. If the body waits for the task, the task's return resumes
///   the body from outside, which is an escape.
///
/// And one kind of false escape: an outside task created after the run started,
/// whose start the hook doesn't see because it is isolated to a default actor or
/// is a `Task.immediate`, counts as the run's if the run is the first to resume
/// it. Its own later trip away is then blamed on the run. So is that of a task
/// forgotten because more than ``OutsideTasks/limit`` came after it. Concurrent
/// runs that share an actor can fail as
/// ``EscapeEvidence/Kind/sharedWithAnotherRun``, depending on timing.
///
/// - Parameter horizon: the furthest virtual time the run may reach. A run
///   whose next sleeper lies beyond it fails with
///   ``VirtualTimeError/horizonExceeded(horizon:nextDeadline:)`` instead of
///   advancing, so a pipeline that never settles is reported rather than
///   simulated forever.
/// - Parameter onlyTasksHop: under `.singleThreaded`, makes an order the same
///   whatever else the process does (``VirtualTimeScheduler/divert(_:)``).
/// - Parameter graceWindow: how long the run waits, in real time, for work
///   from outside before it calls itself deadlocked, and for the tasks its body
///   left behind.
/// - Parameter cancellation: ends the run with `CancellationError` once it is
///   asked for. Without one, the run takes no notice when the calling task is
///   cancelled. The laws rely on that: a check that was cancelled would otherwise
///   report a law as broken.
/// - Parameter report: told whether the body left a task unfinished, when the
///   run is being ended by force, and whether the body tried to start another
///   run. With one, the tasks asleep on the clock at the end are cancelled, and
///   not only woken.
/// - Parameter hook: a test's own, to try what happens when it is taken.
func runInVirtualTime<Value: Sendable>(
    horizon: Duration? = nil,
    order: JobOrder = .fifo,
    threading: ThreadingModel = .splitAtHops,
    onlyTasksHop: Bool = false,
    stepLimit: Int = StepBudget.defaultDriveLimit,
    graceWindow: Duration = VirtualTimeScheduler.defaultGraceWindow,
    cancellation: RunCancellation? = nil,
    trace: ScheduleTrace? = nil,
    report: RunReport? = nil,
    hook: GlobalEnqueueHook = .shared,
    _ body: @escaping @Sendable (VirtualClock) async throws -> Value
) async throws -> Value {
    // From inside a run, the outer body would be resumed from the inner
    // run's thread, escape the outer scheduler, and leave it reporting a
    // deadlock that is not one. Refused instead.
    if let outer = VirtualTimeScheduler.current {
        outer.noteNestedRun()
        throw VirtualTimeError.nestedRun
    }
    RunOrderLog.current?.record(order, threading)
    let scheduler = VirtualTimeScheduler(
        order: order,
        threading: threading,
        onlyTasksHop: onlyTasksHop,
        stepLimit: stepLimit,
        graceWindow: graceWindow,
        leftoverAllowance: LeftoverAllowance.current,
        cancellation: cancellation,
        trace: trace,
        report: report
    )
    let started = try scheduler.begin(hook: hook, body)
    return try await withCheckedThrowingContinuation { continuation in
        // A thread of its own rather than a cooperative one: the run loop
        // blocks for the whole run, and a blocked pool thread is one the rest
        // of the process cannot use.
        let thread = Thread {
            continuation.resume(with: scheduler.finish(started, horizon: horizon))
        }
        thread.start()
    }
}
