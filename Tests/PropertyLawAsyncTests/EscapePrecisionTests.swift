import Foundation
@testable import PropertyLawAsync
import Testing

/// A default actor that tasks wait on while they are isolated to it.
private actor WaitingWorker {
    private var steps = 0

    /// Sleep on `clock`, then do `work`, from a task isolated to this actor.
    func start(sleepingOn clock: VirtualClock, then work: @escaping @Sendable () async -> Void) {
        Task {
            try? await clock.sleep(for: .seconds(3_600))
            steps += 1
            await work()
            steps += 1
        }
    }

    /// Wait here, on the actor, for `slot`, and then for Dispatch.
    func wait(for slot: ContinuationSlot) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            steps += 1
            slot.store(continuation)
        }
        steps += 1
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            outsideQueue.asyncAfter(deadline: .now() + .milliseconds(5)) {
                continuation.resume()
            }
        }
        steps += 1
    }
}

/// Keeps the handles of tasks a run started.
private final class Kept: @unchecked Sendable {
    private let lock = NSLock()
    private var tasks: [Task<Void, Never>] = []

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return tasks.count
    }

    func keep(_ more: [Task<Void, Never>]) {
        lock.lock()
        tasks += more
        lock.unlock()
    }
}

/// What a run must not take for an escape of its own: a task left parked, what
/// teardown sets off, and what tasks from outside do.
struct EscapePrecisionTests {
    /// Where a sleeper goes once teardown has woken it.
    enum NextStop: String, CaseIterable, Sendable {
        case mainActor, realSleep, customExecutor

        func go() async {
            switch self {
            case .mainActor: await MainCounter.add()
            case .realSleep: try? await Task.sleep(for: .milliseconds(5))
            case .customExecutor: _ = await QueueBoundActor().touch()
            }
        }
    }

    /// Where a task from outside the run starts.
    enum Origin: String, CaseIterable, Sendable {
        case detached, mainActor, customExecutor

        func start(_ work: @escaping @Sendable () async -> Void) async {
            switch self {
            case .detached:
                Task.detached {
                    await work()
                }

            case .mainActor:
                Task { @MainActor in
                    MainCounter.add()
                    await work()
                }

            case .customExecutor:
                await QueueBoundActor().start(work)
            }
        }
    }

    // MARK: Tasks left in the run

    @Test func aTaskLeftParkedIsNotAnEscapeAndIsReported() async throws {
        let lot = ParkingLot()
        let report = RunReport()
        let ended = try await verdict(graceWindow: .milliseconds(20), report: report) { _ in
            Task {
                await lot.park()
            }
            return 1
        }
        lot.open()
        #expect(ended == .success(1))
        #expect(report.leftATaskUnfinished)
    }

    /// A finished task lets go of the token even while its handle is kept, so
    /// a run that left nothing behind waits for nothing.
    @Test func aRunWhoseTasksHaveFinishedDoesNotWait() async throws {
        let allowance = LeftoverAllowance()
        let report = RunReport()
        let kept = Kept()
        let ended = try await LeftoverAllowance.$current.withValue(allowance) {
            try await verdict(report: report) { clock in
                let first = Task<Void, Never> {
                    try? await clock.sleep(for: .milliseconds(1))
                }
                let second = Task.detached {}
                kept.keep([first, second])
                await first.value
                await second.value
                async let third: Void = clock.settle()
                await withTaskGroup(of: Void.self) { group in
                    for _ in 0 ..< 3 {
                        group.addTask {
                            await Task.yield()
                        }
                    }
                }
                await third
                return 1
            }
        }
        #expect(ended == .success(1))
        #expect(kept.count == 2)
        #expect(report.leftATaskUnfinished == false)
        #expect(allowance.waits(.forASign) == 0, "the run waited though every task had finished")
    }

    // MARK: What teardown sets off

    /// Teardown wakes a sleeper an hour early. Where it goes next is no fault
    /// of the code under test, which a real clock would have left asleep.
    @Test(arguments: NextStop.allCases)
    func aSleeperWokenByTeardownMayLeave(_ next: NextStop) async throws {
        let woken = Latch()
        let ended = try await verdict { clock in
            Task {
                try? await clock.sleep(for: .seconds(3_600))
                woken.set()
                await next.go()
            }
            try await clock.sleep(for: .seconds(1))
            return 1
        }
        #expect(ended == .success(1))
        #expect(woken.isSet)
    }

    /// The same from inside an actor. The task then uses the run's clock from
    /// outside, a sign that names no task.
    @Test func aSleeperWokenInAnActorMayLeaveAndUseTheClock() async throws {
        let ended = try await verdict { clock in
            let worker = WaitingWorker()
            await worker.start(sleepingOn: clock) {
                await pauseOutside(milliseconds: 1)
                await MainCounter.add()
                try? await clock.sleep(for: .seconds(1))
            }
            try await clock.sleep(for: .seconds(1))
            return 1
        }
        #expect(ended == .success(1))
    }

    /// Teardown wakes a sleeper, and that resumes another task, which was not
    /// asleep on the clock. Both are excused.
    @Test func aTaskThatAWokenSleeperResumesMayLeave() async throws {
        let slot = ContinuationSlot()
        let ended = try await verdict { clock in
            let worker = WaitingWorker()
            Task {
                await worker.wait(for: slot)
                await pauseOutside(milliseconds: 1)
            }
            Task {
                try? await clock.sleep(for: .seconds(3_600))
                slot.resume()
            }
            try await clock.sleep(for: .seconds(1))
            return slot.stored.isSet
        }
        #expect(ended == .success(true))
    }

    /// The same by way of a Dispatch queue, so the other task comes back from
    /// another thread before teardown has run any job of it.
    @Test(arguments: [false, true])
    func aTaskThatAWokenSleeperWakesThroughAQueueIsNoEscape(byCancelling: Bool) async throws {
        let slot = ContinuationSlot()
        let ended = try await verdict { clock in
            let waiting = Task {
                await withTaskCancellationHandler {
                    await slot.park()
                } onCancel: {
                    outsideQueue.async { slot.resume() }
                }
            }
            Task {
                try? await clock.sleep(for: .seconds(3_600))
                if byCancelling {
                    waiting.cancel()
                } else {
                    outsideQueue.async { slot.resume() }
                }
            }
            try await clock.sleep(for: .seconds(1))
            return slot.stored.isSet
        }
        #expect(ended == .success(true))
    }

    // MARK: Tasks from outside

    /// A task from outside, started while the run is going on and resumed by
    /// it, then leaves for Dispatch in its own code. Its ID is higher than the
    /// root's, so its age doesn't tell.
    @Test(arguments: Origin.allCases)
    func anOutsideTaskNewerThanTheRunIsNotTheRuns(_ origin: Origin) async throws {
        let outside = ResumedByTheRun()
        let ended = try await outside.verdict(startingWith: origin.start)
        #expect(ended == .success(true), "\(ended)")
        #expect(outside.resumedInTheRun.isSet, "the run did not resume the outside task")
    }

    /// The outside task asks for `MainActor` on the run's own thread.
    @Test func anOutsideTaskThatGoesToMainActorIsNotTheRuns() async throws {
        let outside = ResumedByTheRun { await MainCounter.add() }
        let ended = try await outside.verdict(startingWith: Origin.detached.start)
        #expect(ended == .success(true), "\(ended)")
        #expect(outside.resumedInTheRun.isSet, "the run did not resume the outside task")
    }

    /// A known limit: the hook doesn't see these tasks start. The first job of
    /// one that starts isolated to a default actor is the actor's, and carries no
    /// task ID, and an immediate task starts without a job. So the run takes the
    /// task for one of its own.
    @Test(arguments: [false, true])
    func anOutsideTaskWhoseStartIsNotSeenIsStillBlamedOnTheRun(immediate: Bool) async throws {
        guard !immediate || hasImmediateTasks else { return }
        let giveUp = ContinuousClock.now.advanced(by: patience)
        var ended: Result<Bool, VirtualTimeError>
        repeat {
            ended = try await ResumedByTheRun().verdict { work in
                if immediate {
                    startImmediately(work)
                } else {
                    await ActorStartedWorker().start(work)
                }
            }
        } while ended == .success(true) && ContinuousClock.now < giveUp
        guard case .failure(.escaped(_, evidence: .taskResumedFromOutside)) = ended else {
            Issue.record("expected the run to be blamed, got \(ended)")
            return
        }
    }

    /// Run A ends with a task of its own still parked, and run B, which began
    /// before the task was created, resumes it. It is no more B's than any
    /// other outside task.
    @Test func aTaskLeftByAnEndedRunIsNotTheNextRuns() async throws {
        let taskOfA = ResumedByTheRun()
        let endedB = try await taskOfA.verdict { work in
            _ = try? await verdict(graceWindow: .zero) { _ in
                Task {
                    await work()
                }
                return 1
            }
        }
        #expect(endedB == .success(true), "\(endedB)")
        #expect(taskOfA.resumedInTheRun.isSet, "run B did not resume the task of run A")
    }
}
