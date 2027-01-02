/// A default actor that starts a task isolated to itself, which leaves the
/// actor without an enqueue.
actor ActorStartedWorker {
    private var started = 0

    func start(_ work: @escaping @Sendable () async -> Void) {
        Task {
            started += 1
            await work()
        }
    }
}
