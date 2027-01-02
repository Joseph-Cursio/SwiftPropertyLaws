import Foundation

/// The first sign that some of a run's work left its scheduler. Set from
/// whichever thread sees it; read by the scheduler's own thread.
final class EscapeEvidence: @unchecked Sendable {
    /// How the escape showed itself.
    enum Kind: Equatable, Sendable, CustomStringConvertible {
        /// A task of the run was enqueued from a thread outside the run: a
        /// continuation resumed by Dispatch, say, or the hop back from
        /// `MainActor` or a custom executor.
        case taskResumedFromOutside
        /// The body finished on a thread outside the run, with no enqueue for
        /// the hook to see: run there by a default actor that an outside task
        /// was holding, say.
        case bodyFinishedOutside
        /// The run's virtual clock was used from a thread outside the run.
        case clockUsedFromOutside
        /// A task of the run was run by another live run, which resumed it:
        /// the two share an actor or a continuation. Only the run whose task
        /// left reports it.
        case sharedWithAnotherRun
        /// A task of the run was sent to `MainActor`, to start or go on there.
        /// Seen as it leaves, so it need not come back (``MainActorDoor``).
        case wentToMainActor
        /// A task the body left behind finished on a thread outside the run.
        case taskFinishedOutside

        var description: String {
            switch self {
            case .taskResumedFromOutside:
                return "a task of the run was resumed from another thread (a continuation resumed by Dispatch, "
                    + "or the hop back from MainActor or a custom executor)"

            case .bodyFinishedOutside:
                return "the body finished on another thread (an actor held outside the run ran it there)"

            case .clockUsedFromOutside:
                return "the virtual clock was used from another thread"

            case .sharedWithAnotherRun:
                return "a task of the run was run by another run going on at the same time (they share an "
                    + "actor or a continuation)"

            case .wentToMainActor:
                return "a task of the run went to MainActor"

            case .taskFinishedOutside:
                return "a task the body left behind finished on another thread"
            }
        }

        /// The same for the author of a test, who has never heard of a run.
        var inATestsWords: String {
            switch self {
            case .taskResumedFromOutside:
                return "one of its tasks was resumed from another thread"

            case .bodyFinishedOutside:
                return "the body ended on another thread"

            case .clockUsedFromOutside:
                return "the clock was used from another thread"

            case .sharedWithAnotherRun:
                return "one of its tasks was resumed by another test that runs at the same time and shares an "
                    + "actor with this one"

            case .wentToMainActor:
                return "one of its tasks went to MainActor"

            case .taskFinishedOutside:
                return "a task that the body left behind ended on another thread"
            }
        }
    }

    private let lock = NSLock()
    private var first: Kind?
    private var restIsExcused = false

    var kind: Kind? {
        lock.lock()
        defer { lock.unlock() }
        return first
    }

    /// Wait up to `window` of real time for a sign of an escape. Every way work
    /// from outside can show itself — a job handed back or enqueued in the run,
    /// the body finishing, the clock used — records it here before it changes
    /// anything else, so this is the one thing to watch. Polls, because a run
    /// that has to ask is already a failure. `isCancelled` ends the wait early,
    /// and then this says `true` as well: there is something to look at.
    func appears(within window: Duration, orUntil isCancelled: () -> Bool = { false }) -> Bool {
        let giveUp = ContinuousClock.now.advanced(by: window)
        while kind == nil, !isCancelled() {
            guard ContinuousClock.now < giveUp else { return false }
            Thread.sleep(forTimeInterval: 0.001)
        }
        return true
    }

    /// Keep the first sign; later ones add nothing to the verdict.
    func record(_ kind: Kind) {
        lock.lock()
        if first == nil, !restIsExcused {
            first = kind
        }
        lock.unlock()
    }

    /// Teardown is about to run a job. It wakes sleepers long before their
    /// time, so what they do next is teardown's doing and not the run's. That
    /// includes what any other task does, since a woken one may have resumed or
    /// cancelled it, and by way of another thread. So no sign counts from here
    /// on, though one of them may have been the run's own.
    func excuseTheRest() {
        lock.lock()
        restIsExcused = true
        lock.unlock()
    }
}
