@testable import PropertyLawAsync

/// An actor whose executor is a virtual-time run's own scheduler, so a task
/// from outside the run that calls it is enqueued on that scheduler directly,
/// not through the global enqueue hook.
actor SchedulerBoundActor {
    private let scheduler: VirtualTimeScheduler
    private var touches = 0

    init(scheduler: VirtualTimeScheduler) {
        self.scheduler = scheduler
    }

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        scheduler.asUnownedSerialExecutor()
    }

    /// Changes the actor, because a release build skips the trip to an actor
    /// for a method that only returns a constant.
    func touch() -> Int {
        touches += 1
        return touches
    }
}
