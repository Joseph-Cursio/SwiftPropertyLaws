import Dispatch

/// What a run's own task gets when it asks for `MainActor`'s executor: a
/// stand-in that notes every job sent there, and sends it on.
///
/// Asking is no sign of going. The runtime also asks when it casts a value
/// whose conformance is isolated to `MainActor`, as `String(describing:)` may
/// do, and when code reads `MainActor.sharedUnownedExecutor`. Only a job that
/// is enqueued here leaves the run. It then runs on the real executor.
///
/// One instance for the process, since the reference can outlive the run: a
/// `MainActor` function goes back to the executor it looked up when it started,
/// and an actor may keep this one as its own. So a job sent here on a run's
/// thread need not be that run's (``RunTasks/ownJob(_:sentToMainActorIn:)``), and
/// an actor that keeps this asks it whether it is on `MainActor`
/// (``checkIsolated()``).
final class MainActorDoor: SerialExecutor {
    static let shared = MainActorDoor()

    func enqueue(_ job: consuming ExecutorJob) {
        let unowned = UnownedJob(job)
        VirtualTimeScheduler.current?.noteTripToMainActor(of: unowned)
        MainActor.shared.enqueue(unowned)
    }

    /// What the runtime asks when it expects this executor and finds another,
    /// such as the real one, which runs the jobs. The same check as the real
    /// one makes. Not `MainActor.preconditionIsolated()`, which on a run's
    /// thread could be given this one and ask again.
    func checkIsolated() {
        dispatchPrecondition(condition: .onQueue(.main))
    }

    func asUnownedSerialExecutor() -> UnownedSerialExecutor {
        UnownedSerialExecutor(ordinary: self)
    }
}
