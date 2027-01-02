import PropertyLawKit

/// What ``withJobOrders(seeds:threading:allowsUnfinishedTasks:_:)`` throws. Its
/// description is the whole message: what happened in which order, what to do
/// about it, and how to run that order alone.
struct JobOrderFailure: Error, CustomStringConvertible {
    enum Cause {
        /// An expectation failed, or an issue was recorded some other way. The
        /// body may have thrown an error too, later or for another reason.
        case recorded(String, andThrown: (any Error)?)
        case thrown(any Error)
        /// The run itself came to no end, or to none that can be trusted.
        case run(VirtualTimeError)
        case unfinishedTask
    }

    let order: JobOrder
    /// How many orders were tried before this one. The first is the default
    /// order, except in a replay, which tries only its own.
    let passedBefore: Int
    let threading: ThreadingModel
    let allowsUnfinishedTasks: Bool
    let cause: Cause

    var description: String {
        text(deterministicHashing: ViolationFormatter.processHasDeterministicHashing)
    }

    /// `deterministicHashing` is the test seam, as in `ViolationFormatter`.
    func text(deterministicHashing: Bool) -> String {
        if case .run(let error) = cause, let message = Self.whyNothingRan(error) { return message }
        var lines = [headline, "  " + reason]
        // The other test's timing decides, so the order alone shows nothing.
        if case .run(.escaped(_, evidence: .sharedWithAnotherRun)) = cause { return lines.joined(separator: "\n") }
        if case .seeded(let seed) = order {
            let scheduling = SchedulingStrategy.seeded.identifier ?? ""
            lines.append(
                "  Replay with seed: \(seed) (scheduling: \(scheduling); threading: \(threading)"
                    + ViolationFormatter.hashingNote(deterministicHashing: deterministicHashing) + ")"
            )
        }
        lines.append("  To run only this order: \(call) { ... }")
        if order != .fifo, threading == .splitAtHops, !isEscape {
            lines.append(
                "  (A lead, not a proof: some simulated orders need two threads at once, "
                    + "and a few may be impossible in your app.)"
            )
        }
        return lines.joined(separator: "\n")
    }

    private var isEscape: Bool {
        if case .run(.escaped) = cause { return true }
        return false
    }

    private var headline: String {
        let orderName = switch order {
        case .fifo: "the default order"
        case .seeded(let seed): "the order of seed \(seed)"
        }
        if isEscape {
            return "withJobOrders can't judge this test: some of its work left the simulation, in \(orderName)."
        }
        let others = passedBefore - 1
        let before = switch others {
        case ..<0: ""
        case 0: " It passed in the default order."
        case 1: " It passed in the default order and 1 other."
        default: " It passed in the default order and \(others) others."
        }
        return "This test fails when its tasks run in \(orderName)." + before
    }

    private var call: String {
        var arguments = switch order {
        case .fifo: ["seeds: 0"]
        case .seeded(let seed): ["replaying: \(seed)"]
        }
        if threading == .singleThreaded { arguments.append("threading: .singleThreaded") }
        if allowsUnfinishedTasks { arguments.append("allowsUnfinishedTasks: true") }
        return "withJobOrders(\(arguments.joined(separator: ", ")))"
    }

    private var reason: String {
        switch cause {
        case let .recorded(issue, error):
            return issue + (error.map { "\n  It also threw an error: \($0)" } ?? "")

        case .thrown(let error):
            return "It threw an error: \(error)"

        case .unfinishedTask:
            return "The body returned, but a task that it had started was still waiting. Nothing in the test would "
                + "wake it, or it was away on real work, such as Task.sleep, or it is a loop that goes on after it "
                + "is cancelled. Cancel the task, wait for it, or finish the stream it reads. If it is meant to stay, "
                + "pass allowsUnfinishedTasks: true."

        case .run(let error):
            return Self.explain(error)
        }
    }

    private static func explain(_ error: VirtualTimeError) -> String {
        switch error {
        case let .deadlock(now, waited):
            return "It got stuck, at \(now) on the clock: every task was waiting, and nothing came to wake one within "
                + "\(waited) of real time. Look for a continuation that is never resumed, a stream that is never "
                + "finished, or tasks that wait for each other. If it was waiting for something real, such as "
                + "Task.sleep, the network or a callback, this says nothing about your code."

        case let .escaped(_, evidence):
            return "What was seen: \(evidence.inATestsWords). This says nothing about your code. " + cure(for: evidence)

        case .stepLimitExceeded(let steps):
            return "It was stopped after \(steps) steps. Look for a loop around Task.yield(), or a timer on the "
                + "clock that keeps going while the body waits for something that never happens."

        case .horizonExceeded, .hookUnavailable, .foreignHookInstalled, .nestedRun:
            return "\(error)"
        }
    }

    private static func cure(for evidence: EscapeEvidence.Kind) -> String {
        if evidence == .sharedWithAnotherRun {
            return "Give each test an actor of its own, or put the tests that share one in a suite with .serialized."
        }
        return "Work leaves through Task.sleep, MainActor, an actor with an executor of its own, the network, files "
            + "and callbacks, and through Task.yield() once the task has called an actor. Sleep on the clock that the "
            + "body is given, and give the code a stand-in for the rest. An actor shared with a test that runs at the "
            + "same time, such as a global actor, does it too: put those tests in a suite with .serialized."
    }

    /// The whole message where no order is to blame, mostly as the body never ran.
    private static func whyNothingRan(_ error: VirtualTimeError) -> String? {
        switch error {
        case .nestedRun:
            return "withJobOrders can't run inside another withJobOrders or the code of a law check, nor can a law "
                + "check that simulates time run inside withJobOrders. Put one call of withJobOrders around the whole "
                + "test, and law checks in tests of their own."

        case .foreignHookInstalled:
            return "withJobOrders can't run while something else decides where tasks run, such as "
                + "withMainSerialExecutor, here or in a test that runs at the same time. Use one or the other."

        case .hookUnavailable:
            return "withJobOrders doesn't work with this Swift runtime: it has no hook for the tasks that code starts."

        case .deadlock, .escaped, .horizonExceeded, .stepLimitExceeded:
            return nil
        }
    }
}
