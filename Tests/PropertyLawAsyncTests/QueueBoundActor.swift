import Dispatch

/// A serial executor that runs each job on a Dispatch queue. Written out
/// rather than `DispatchSerialQueue`, which Linux's Dispatch lacks.
private final class QueueExecutor: SerialExecutor {
    private let queue = DispatchQueue(label: "PropertyLawAsyncTests.QueueExecutor")

    func enqueue(_ job: consuming ExecutorJob) {
        let unowned = UnownedJob(job)
        queue.async {
            unowned.runSynchronously(on: self.asUnownedSerialExecutor())
        }
    }

    func asUnownedSerialExecutor() -> UnownedSerialExecutor {
        UnownedSerialExecutor(ordinary: self)
    }
}

/// An actor whose jobs run on a Dispatch queue, not on whichever executor
/// called it: a custom executor, which the global enqueue hook never sees.
actor QueueBoundActor {
    private let executor = QueueExecutor()
    private var touches = 0

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        executor.asUnownedSerialExecutor()
    }

    /// Changes the actor, because a release build skips the trip to an actor
    /// for a method that only returns a constant.
    func touch() -> Int {
        touches += 1
        return touches
    }

    /// Start a task isolated to this actor, so its first job goes to the
    /// actor's own executor, where the hook doesn't see it.
    func start(_ work: @escaping @Sendable () async -> Void) {
        Task {
            touches += 1
            await work()
        }
    }
}
