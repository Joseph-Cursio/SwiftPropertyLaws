/// Held only by the tasks of one run, so it lives until the last of them has
/// finished.
///
/// The runtime gives a task its task-local values when it is created, and
/// lets go of them when it finishes, even while something still holds the
/// task's handle. So a weak reference to the token answers the one question
/// the job queue can't: is any task of the run still unfinished, wherever it
/// is? That covers a task parked for good, one asleep on a real clock, and one
/// started on `MainActor` that never joined the queue.
final class RunToken: @unchecked Sendable {
    /// The run, for as long as its scheduler lives. Never changed after `init`.
    private(set) weak var run: VirtualTimeScheduler?

    init(of run: VirtualTimeScheduler) {
        self.run = run
    }
}

/// Which run the current task belongs to.
///
/// A `Task {}` and a child task inherit the token from the task that starts
/// them, so a task that has it is the run's own beyond doubt. One without it may
/// be either: a `Task.detached` doesn't inherit the token, so a run is not told
/// when one is left unfinished, and neither does an outside task that the run
/// only resumes.
enum RunMembership {
    @TaskLocal static var token: RunToken?
}
