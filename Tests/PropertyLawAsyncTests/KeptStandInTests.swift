@testable import PropertyLawAsync
import Testing

/// An actor on `MainActor`'s executor, which it asks for once and keeps. Made
/// by a run's own task, it keeps the stand-in. A global actor, so that a task
/// can start there.
@globalActor private actor Keeper {
    static let shared = Keeper()

    nonisolated let unownedExecutor: UnownedSerialExecutor
    private var touches = 0

    init() {
        unownedExecutor = MainActor.sharedUnownedExecutor
    }

    func touch() {
        touches += 1
    }

    func touchIfIsolated() -> Int {
        preconditionIsolated()
        touches += 1
        return touches
    }

    nonisolated func touchFromMainActor() {
        assumeIsolated { $0.touches += 1 }
    }
}

private func useKeeper(startingATaskThere: Bool) async {
    if startingATaskThere {
        await Task { @Keeper in await Keeper.shared.touch() }.value
    } else {
        await Keeper.shared.touch()
    }
}

/// Waits in a function that isn't isolated, and goes back to `MainActor` from
/// wherever it is resumed.
@MainActor private func waitOnMainActor(for slot: ContinuationSlot) async {
    MainCounter.add()
    await slot.park()
    MainCounter.add()
}

/// The stand-in for `MainActor`'s executor can outlive the run whose task was
/// given it: an actor keeps it, or a `MainActor` function goes back to it.
@Suite(.enabled(if: GlobalEnqueueHook.runtimeTellsOfMainActor))
struct KeptStandInTests {
    /// What a run's own task makes in a run that leaves nothing behind.
    private func madeInARun<Made: Sendable>(_ make: @escaping @Sendable () -> Made) async throws -> Made {
        try await verdict { _ in make() }.get()
    }

    /// The actor's jobs run on the real executor, so the runtime has to ask the
    /// stand-in whether that will do. If not, it stops the process.
    @Test func anActorThatKeepsItPassesItsOwnChecks() async throws {
        let kept = try await madeInARun { Keeper() }
        #expect(await kept.touchIfIsolated() == 1)
        await MainActor.run { kept.touchFromMainActor() }
        #expect(await kept.touchIfIsolated() == 3)
    }

    /// A run starts a task that waits on `MainActor`, and ends. The next run
    /// only resumes it.
    @Test func aTaskOfAnEndedRunGoesBackToMainActor() async throws {
        let slot = ContinuationSlot()
        let first = try await verdict { _ in
            Task { await waitOnMainActor(for: slot) }
            return 1
        }
        #expect(first == .failure(.escaped(at: .zero, evidence: .wentToMainActor)))
        #expect(try await slot.stored.isSet(within: patience))
        let second = try await verdict { clock in
            slot.resume()
            await clock.settle()
            return 2
        }
        #expect(second == .success(2), "\(second)")
    }

    /// The same while the first run is still going on, which has claimed the
    /// task. Only the first run's work has left it.
    @Test func aTaskOfAnotherLiveRunGoesBackToMainActor() async throws {
        let secondIsRunning = Latch()
        let secondIsDone = Latch()
        let slot = ContinuationSlot()
        async let second = verdict { clock in
            secondIsRunning.set()
            let giveUp = ContinuousClock.now.advanced(by: patience)
            while !slot.stored.isSet, ContinuousClock.now < giveUp {
                restThisThread()
            }
            slot.resume()
            await clock.settle()
            return slot.stored.isSet
        }
        #expect(try await secondIsRunning.isSet(within: patience))
        // Newer than the second run, so its tasks' IDs say nothing.
        async let first = verdict { _ in
            Task { await waitOnMainActor(for: slot) }
            let giveUp = ContinuousClock.now.advanced(by: patience)
            while !slot.stored.isSet, ContinuousClock.now < giveUp {
                await yieldAndRest()
            }
            while !secondIsDone.isSet, ContinuousClock.now < giveUp {
                restThisThread()
            }
            return true
        }
        let ended = try await second
        secondIsDone.set()
        #expect(ended == .success(true), "\(ended)")
        #expect(try await first == .failure(.escaped(at: .zero, evidence: .wentToMainActor)))
    }

    /// An outside task that the run resumes uses an actor that keeps the
    /// stand-in, or starts a task there.
    @Test(arguments: [true, false], [true, false])
    func anOutsideTaskUsesAnActorThatKeepsIt(startsATaskThere: Bool, older: Bool) async throws {
        try await madeInARun { _ = Keeper.shared }
        let outside = ResumedByTheRun { await useKeeper(startingATaskThere: startsATaskThere) }
        let ended = try await outside.verdict(beforeTheRun: older) { work in
            Task.detached { await work() }
        }
        #expect(ended == .success(true), "\(ended)")
        #expect(outside.resumedInTheRun.isSet, "the run did not resume the outside task")
    }

    /// A run's own task that does the same has left, whether or not it holds the
    /// run's token.
    @Test(arguments: [true, false], [true, false])
    func anOwnTaskThatUsesAnActorThatKeepsItIsAnEscape(startsATaskThere: Bool, detached: Bool) async throws {
        try await madeInARun { _ = Keeper.shared }
        let ended = try await verdict { _ in
            if detached {
                await Task.detached { await useKeeper(startingATaskThere: startsATaskThere) }.value
            } else {
                await useKeeper(startingATaskThere: startsATaskThere)
            }
        }
        #expect(ended.map { true } == .failure(.escaped(at: .zero, evidence: .wentToMainActor)))
    }

    /// Only the run's own tasks are given the stand-in.
    @Test func anOutsideTaskIsGivenTheRealExecutor() async throws {
        let isReal = Latch()
        let outside = ResumedByTheRun {
            let given = unsafeBitCast(MainActor.sharedUnownedExecutor, to: (UInt, UInt).self)
            let standIn = unsafeBitCast(MainActorDoor.shared.asUnownedSerialExecutor(), to: (UInt, UInt).self)
            if given != standIn {
                isReal.set()
            }
        }
        let ended = try await outside.verdict { work in
            Task.detached { await work() }
        }
        #expect(ended == .success(true), "\(ended)")
        #expect(outside.resumedInTheRun.isSet, "the run did not resume the outside task")
        #expect(isReal.isSet)
    }
}
