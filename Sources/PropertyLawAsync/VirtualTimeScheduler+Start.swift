extension VirtualTimeScheduler {
    /// Create the run's root task from the calling task, whose task-local values
    /// it then has: `Test.current`, and whatever the code under test reads.
    /// Nothing of it runs yet. While this scheduler is the thread's current one,
    /// the hook puts the root's first job straight into the queue, so it never
    /// visits the runtime's own threads, which would make it an outside task.
    func begin<Value: Sendable>(
        hook: GlobalEnqueueHook = .shared,
        _ body: @escaping @Sendable (VirtualClock) async throws -> Value
    ) throws -> StartedRun<Value> {
        try hook.acquire()
        RunRegistry.shared.begin(self)
        let timeline = VirtualTimeline(owner: self)
        let outcome = RunOutcome<Value>()
        Self.current = self
        defer { Self.current = nil }
        let root = startRoot(VirtualClock(timeline: timeline), outcome, body)
        return StartedRun(root: root, timeline: timeline, outcome: outcome, hook: hook)
    }

    /// Start the task that runs `body`, the first of the run's. A function of
    /// its own, so that nothing on the calling thread holds the token after it
    /// returns: only the tasks that inherited it do. At a fixed priority, because
    /// the caller's would change what a stored seed replays.
    private func startRoot<Value: Sendable>(
        _ clock: VirtualClock,
        _ outcome: RunOutcome<Value>,
        _ body: @escaping @Sendable (VirtualClock) async throws -> Value
    ) -> Task<Void, Never> {
        let token = RunToken(of: self)
        unfinished = token
        return RunMembership.$token.withValue(token) {
            Task(priority: .medium) {
                let result: Result<Value, Error>
                do {
                    result = .success(try await body(clock))
                } catch {
                    result = .failure(error)
                }
                // Before the result, so a run that sees the result also sees
                // why it cannot keep it.
                if Self.current !== self {
                    self.evidence.record(.bodyFinishedOutside)
                }
                outcome.record(result)
            }
        }
    }
}
