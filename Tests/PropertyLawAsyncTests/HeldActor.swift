import Foundation

/// A default actor that a task outside a run can hold, blocking its thread,
/// so a task of the run that calls it waits in the actor's queue. When the
/// holder lets go, the actor's processing job runs it on the runtime. That
/// job belongs to no task, so the global enqueue hook does not hand it back
/// to the run.
actor HeldActor {
    private var touches = 0

    /// Block this actor's thread, setting `holding` once the actor is held,
    /// until `reached` is set and `seconds` more of real time have passed.
    /// Waiting for `reached` rather than a fixed time keeps the actor held
    /// however late, under load, the caller gets to it.
    func hold(holding: Latch, until reached: Latch, thenFor seconds: TimeInterval) {
        holding.set()
        let giveUp = ContinuousClock.now.advanced(by: patience)
        while !reached.isSet, ContinuousClock.now < giveUp {
            Thread.sleep(forTimeInterval: 0.001)
        }
        Thread.sleep(forTimeInterval: seconds)
    }

    /// Changes the actor, because a release build skips the trip to an actor
    /// for a method that only returns a constant.
    func touch() -> Int {
        touches += 1
        return touches
    }
}
