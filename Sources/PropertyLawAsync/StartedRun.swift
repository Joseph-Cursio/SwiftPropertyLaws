/// A run whose root task exists and whose first job is queued, on its way from
/// the thread that started it to the one that runs it. It must not hold the run's
/// token, or every run would look unfinished (``RunMembership``).
struct StartedRun<Value: Sendable>: Sendable {
    let root: Task<Void, Never>
    let timeline: VirtualTimeline
    let outcome: RunOutcome<Value>
    let hook: GlobalEnqueueHook
}
