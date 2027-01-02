@testable import PropertyLawAsync
import PropertyLawKit
import Testing

/// What a failure says, word for word.
struct JobOrderFailureTests {
    private struct Broken: Error, CustomStringConvertible {
        let description = "broken"
    }

    private static let lead = "  (A lead, not a proof: some simulated orders need two threads at once, and a few may "
        + "be impossible in your app.)"
    private static let noHashing = "SWIFT_DETERMINISTIC_HASHING is not set to 1, so a replay may differ if the code "
        + "under test iterates a Dictionary or Set"

    private static func text(
        _ cause: JobOrderFailure.Cause,
        order: JobOrder = .seeded(17),
        passedBefore: Int = 17,
        threading: ThreadingModel = .splitAtHops,
        allowsUnfinishedTasks: Bool = false,
        deterministicHashing: Bool = true
    ) -> [String] {
        JobOrderFailure(
            order: order,
            passedBefore: passedBefore,
            threading: threading,
            allowsUnfinishedTasks: allowsUnfinishedTasks,
            cause: cause
        )
        .text(deterministicHashing: deterministicHashing)
        .split(separator: "\n")
        .map(String.init)
    }

    // MARK: The layout

    @Test func aSeededOrder() {
        #expect(Self.text(.recorded("Expectation failed: a == b", andThrown: nil), deterministicHashing: false) == [
            "This test fails when its tasks run in the order of seed 17. It passed in the default order and 16 others.",
            "  Expectation failed: a == b",
            "  Replay with seed: 17 (scheduling: seeded/1; threading: split-at-hops; \(Self.noHashing))",
            "  To run only this order: withJobOrders(replaying: 17) { ... }",
            Self.lead,
        ])
    }

    @Test func aSeededOrderWithOneThreadAndFixedHashing() {
        let lines = Self.text(.thrown(Broken()), threading: .singleThreaded, allowsUnfinishedTasks: true)
        #expect(lines == [
            "This test fails when its tasks run in the order of seed 17. It passed in the default order and 16 others.",
            "  It threw an error: broken",
            "  Replay with seed: 17 (scheduling: seeded/1; threading: single-threaded)",
            "  To run only this order: withJobOrders(replaying: 17, threading: .singleThreaded, "
                + "allowsUnfinishedTasks: true) { ... }",
        ])
    }

    /// It has no seed, and it needs no second thread.
    @Test func theDefaultOrder() {
        #expect(Self.text(.thrown(Broken()), order: .fifo, passedBefore: 0) == [
            "This test fails when its tasks run in the default order.",
            "  It threw an error: broken",
            "  To run only this order: withJobOrders(seeds: 0) { ... }",
        ])
    }

    @Test(arguments: [
        (0, ""),
        (1, " It passed in the default order."),
        (2, " It passed in the default order and 1 other."),
        (3, " It passed in the default order and 2 others."),
    ])
    func whatPassedBefore(count: Int, sentence: String) {
        #expect(Self.text(.unfinishedTask, passedBefore: count)[0]
            == "This test fails when its tasks run in the order of seed 17." + sentence)
    }

    /// The process's own setting decides, as for the laws.
    @Test func theDescriptionUsesTheProcesssHashing() {
        let failure = JobOrderFailure(
            order: .seeded(1),
            passedBefore: 1,
            threading: .splitAtHops,
            allowsUnfinishedTasks: false,
            cause: .unfinishedTask
        )
        let isSet = ViolationFormatter.processHasDeterministicHashing
        #expect(failure.description == failure.text(deterministicHashing: isSet))
        #expect(failure.description.contains(Self.noHashing) != isSet)
    }

    // MARK: The reasons

    /// The error may say more than the expectation that failed before it.
    @Test func anErrorAfterAFailedExpectationIsNotLost() {
        #expect(Self.text(.recorded("Expectation failed: a == b", andThrown: Broken()))[1 ... 2] == [
            "  Expectation failed: a == b",
            "  It also threw an error: broken",
        ])
    }

    @Test func anUnfinishedTask() {
        #expect(Self.text(.unfinishedTask)[1] == "  The body returned, but a task that it had started was still "
            + "waiting. Nothing in the test would wake it, or it was away on real work, such as Task.sleep, or it is "
            + "a loop that goes on after it is cancelled. Cancel the task, wait for it, or finish the stream it reads. "
            + "If it is meant to stay, pass allowsUnfinishedTasks: true.")
    }

    @Test func aTestThatGotStuck() {
        let lines = Self.text(.run(.deadlock(stuckAt: .milliseconds(300), waited: .milliseconds(100))))
        #expect(lines[1] == "  It got stuck, at 0.3 seconds on the clock: every task was waiting, and nothing came to "
            + "wake one within 0.1 seconds of real time. Look for a continuation that is never resumed, a stream that "
            + "is never finished, or tasks that wait for each other. If it was waiting for something real, such as "
            + "Task.sleep, the network or a callback, this says nothing about your code.")
        #expect(lines.last == Self.lead)
    }

    @Test func aTestThatGoesOnForEver() {
        #expect(Self.text(.run(.stepLimitExceeded(steps: 1_000_000)))[1] == "  It was stopped after 1000000 steps. "
            + "Look for a loop around Task.yield(), or a timer on the clock that keeps going while the body waits for "
            + "something that never happens.")
    }

    /// Nothing it says may read as a failure of the code under test.
    @Test func aTestThatLeftTheSimulation() {
        #expect(Self.text(.run(.escaped(at: .zero, evidence: .wentToMainActor))) == [
            "withJobOrders can't judge this test: some of its work left the simulation, in the order of seed 17.",
            "  What was seen: one of its tasks went to MainActor. This says nothing about your code. Work leaves "
                + "through Task.sleep, MainActor, an actor with an executor of its own, the network, files and "
                + "callbacks, and through Task.yield() once the task has called an actor. Sleep on the clock that the "
                + "body is given, and give the code a stand-in for the rest. An actor shared with a test that runs at "
                + "the same time, such as a global actor, does it too: put those tests in a suite with .serialized.",
            "  Replay with seed: 17 (scheduling: seeded/1; threading: split-at-hops)",
            "  To run only this order: withJobOrders(replaying: 17) { ... }",
        ])
    }

    /// Alone, the test would pass in the same order, so it names no seed.
    @Test func aTestThatSharesAnActorWithAnother() {
        #expect(Self.text(.run(.escaped(at: .zero, evidence: .sharedWithAnotherRun))) == [
            "withJobOrders can't judge this test: some of its work left the simulation, in the order of seed 17.",
            "  What was seen: one of its tasks was resumed by another test that runs at the same time and shares an "
                + "actor with this one. This says nothing about your code. Give each test an actor of its own, or put "
                + "the tests that share one in a suite with .serialized.",
        ])
    }

    @Test(arguments: [
        (EscapeEvidence.Kind.taskResumedFromOutside, "one of its tasks was resumed from another thread"),
        (.bodyFinishedOutside, "the body ended on another thread"),
        (.clockUsedFromOutside, "the clock was used from another thread"),
        (
            .sharedWithAnotherRun,
            "one of its tasks was resumed by another test that runs at the same time and shares an actor with this one"
        ),
        (.wentToMainActor, "one of its tasks went to MainActor"),
        (.taskFinishedOutside, "a task that the body left behind ended on another thread"),
    ])
    func whatWasSeen(sign: EscapeEvidence.Kind, words: String) {
        #expect(sign.inATestsWords == words)
    }

    // MARK: Where nothing ran

    /// No order is to blame, so the message names none.
    @Test(arguments: [
        (
            VirtualTimeError.nestedRun,
            "withJobOrders can't run inside another withJobOrders or the code of a law check, nor can a law check "
                + "that simulates time run inside withJobOrders. Put one call of withJobOrders around the whole test, "
                + "and law checks in tests of their own."
        ),
        (
            .foreignHookInstalled,
            "withJobOrders can't run while something else decides where tasks run, such as withMainSerialExecutor, "
                + "here or in a test that runs at the same time. Use one or the other."
        ),
        (
            .hookUnavailable,
            "withJobOrders doesn't work with this Swift runtime: it has no hook for the tasks that code starts."
        ),
    ])
    func whyNothingRan(error: VirtualTimeError, message: String) {
        #expect(Self.text(.run(error)) == [message])
    }
}
