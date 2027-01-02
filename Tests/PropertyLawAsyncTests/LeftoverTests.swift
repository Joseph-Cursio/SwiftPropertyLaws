import Foundation
@testable import PropertyLawAsync
import Testing

/// Holds a task the run's body started, so the test can end it.
private final class TaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<Void, Never>?

    func hold(_ task: Task<Void, Never>) {
        lock.lock()
        self.task = task
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        task?.cancel()
        lock.unlock()
    }
}

/// Work the body starts and returns without waiting for. If it left the run,
/// the run must say so, though the body got its result.
struct LeftoverTests {
    /// Ways out of a run that end well inside the grace window.
    enum WayOut: String, CaseIterable, Sendable {
        case realSleep, dispatch, customExecutor

        func take() async {
            switch self {
            case .realSleep: try? await Task.sleep(for: .milliseconds(10))
            case .dispatch: await pauseOutside()
            case .customExecutor: _ = await QueueBoundActor().touch()
            }
        }
    }

    @Test(arguments: WayOut.allCases)
    func aTaskLeftBehindThatIsAwayIsAnEscape(_ way: WayOut) async throws {
        let ended = try await escapingVerdict(leftBehind: true) { _ in
            Task {
                await way.take()
            }
            return 1
        }
        switch (way, ended) {
        // A continuation always comes back through the hook. The other two may
        // end where they went.
        case (_, .failure(.escaped(_, evidence: .taskResumedFromOutside))),
             (.realSleep, .failure(.escaped(_, evidence: .taskFinishedOutside))),
             (.customExecutor, .failure(.escaped(_, evidence: .taskFinishedOutside))):
            break

        default:
            Issue.record("expected an escape seen as it comes back, got \(ended)")
        }
    }

    /// A task started on a default actor leaves it without an enqueue, so the
    /// run never claims it and isn't told when it comes back. That it finished
    /// elsewhere is the only sign.
    @Test func aTaskTheRunNeverClaimedIsSeenToFinishElsewhere() async throws {
        let ended = try await escapingVerdict(leftBehind: true) { _ in
            let worker = ActorStartedWorker()
            await worker.start {
                await pauseOutside()
            }
            return 1
        }
        guard case .failure(.escaped(_, evidence: .taskFinishedOutside)) = ended else {
            Issue.record("expected an escape seen as a task finishing outside, got \(ended)")
            return
        }
        #expect(EscapeEvidence.Kind.taskFinishedOutside.description.contains("left behind"))
    }

    /// A body that fails is no exception: virtual time may have moved while the
    /// work was away, so the failure can't be trusted either.
    @Test func workLeftBehindByABodyThatThrowsIsAnEscape() async throws {
        let giveUp = ContinuousClock.now.advanced(by: patience)
        var caught: (any Error)?
        repeat {
            do {
                _ = try await runInVirtualTime { _ -> Int in
                    Task {
                        await pauseOutside()
                    }
                    throw CancellationError()
                }
            } catch {
                caught = error
            }
        } while caught is CancellationError && ContinuousClock.now < giveUp
        guard case .escaped = caught as? VirtualTimeError else {
            Issue.record("expected an escape, got \(String(describing: caught))")
            return
        }
    }

    /// The work that came back is run, and a sleep on the run's clock after it
    /// is cut short, so that none of it outlives the run. Work that comes back
    /// just as the window ends is seen, but there is no time left to finish it, so
    /// the run is repeated until ``patience`` runs out.
    @Test func aTaskThatComesBackFinishesBeforeTheRunReturns() async throws {
        let giveUp = ContinuousClock.now.advanced(by: patience)
        var finished = false
        repeat {
            let latch = Latch()
            let ended = try await escapingVerdict(leftBehind: true) { clock in
                Task {
                    await pauseOutside()
                    await clock.settle()
                    try? await clock.sleep(for: .seconds(1))
                    latch.set()
                }
                return 1
            }
            guard case .failure(.escaped) = ended else {
                Issue.record("expected an escape, got \(ended)")
                return
            }
            finished = latch.isSet
        } while !finished && ContinuousClock.now < giveUp
        #expect(finished)
    }

    /// A run that knows it escaped while its body is still away, here because
    /// of the trip to `MainActor`, gives the body the time to come back and
    /// finish in the run.
    @Test(.enabled(if: GlobalEnqueueHook.runtimeTellsOfMainActor))
    func anEscapedBodyFinishesInTheRun() async throws {
        let giveUp = ContinuousClock.now.advanced(by: patience)
        var finished = false
        repeat {
            let latch = Latch()
            let ended = try await verdict { _ in
                await MainCounter.add()
                await pauseOutside()
                if VirtualTimeScheduler.current != nil {
                    latch.set()
                }
            }
            guard case .failure(.escaped(_, evidence: .wentToMainActor)) = ended else {
                Issue.record("expected an escape seen as a trip to MainActor, got \(ended)")
                return
            }
            finished = latch.isSet
        } while !finished && ContinuousClock.now < giveUp
        #expect(finished)
    }

    /// When the work comes back depends on real time, so the trace, which a
    /// replay must match, ends with teardown.
    @Test func workThatComesBackIsNotInTheTrace() async throws {
        let giveUp = ContinuousClock.now.advanced(by: patience)
        var trace: ScheduleTrace
        var ranInTheRun: Bool
        repeat {
            let latch = Latch()
            let steps = ScheduleTrace()
            _ = try? await runInVirtualTime(trace: steps) { _ in
                Task {
                    await pauseOutside()
                    if VirtualTimeScheduler.current != nil {
                        latch.set()
                    }
                }
            }
            trace = steps
            ranInTheRun = latch.isSet
        } while !ranInTheRun && ContinuousClock.now < giveUp
        #expect(ranInTheRun)
        #expect(trace.verdictStep == trace.steps.count)
    }

    // MARK: MainActor

    /// The run sees the task leave, so it doesn't matter when it comes back,
    /// and no window is needed.
    @Test(.enabled(if: GlobalEnqueueHook.runtimeTellsOfMainActor), arguments: [true, false])
    func aTripToMainActorNeedsNoWindow(bodyWaits: Bool) async throws {
        let ended = try await verdict(graceWindow: .zero) { _ in
            let trip = Task {
                await MainCounter.add()
            }
            if bodyWaits {
                await trip.value
            }
            return 1
        }
        #expect(ended == .failure(.escaped(at: .zero, evidence: .wentToMainActor)))
        #expect(EscapeEvidence.Kind.wentToMainActor.description.contains("MainActor"))
    }

    /// It never joins the run's queue, and has finished before the body
    /// returns.
    @Test(.enabled(if: GlobalEnqueueHook.runtimeTellsOfMainActor))
    func aTaskStartedOnMainActorThatEndsDuringTheRunIsAnEscape() async throws {
        let ended = try await verdict { _ in
            let done = Latch()
            Task { @MainActor in
                MainCounter.add()
                done.set()
            }
            let giveUp = ContinuousClock.now.advanced(by: patience)
            while !done.isSet, ContinuousClock.now < giveUp {
                await yieldAndRest()
            }
            return done.isSet
        }
        #expect(ended == .failure(.escaped(at: .zero, evidence: .wentToMainActor)))
    }

    // MARK: What is not seen

    /// A known limit: work away for longer than the window looks the same as a
    /// task parked in the run, so the body's result stands. The report says
    /// that something was left.
    @Test func workAwayForLongerThanTheWindowIsOnlyReportedAsUnfinished() async throws {
        let report = RunReport()
        let sleeper = TaskBox()
        let ended = try await verdict(graceWindow: .milliseconds(20), report: report) { _ in
            sleeper.hold(Task {
                try? await Task.sleep(for: .seconds(60))
            })
            return 1
        }
        sleeper.cancel()
        #expect(ended == .success(1))
        #expect(report.leftATaskUnfinished)
    }

    /// A known limit: a detached task doesn't inherit the run's token, so the
    /// run doesn't know that it is unfinished and doesn't wait for it.
    @Test func aDetachedTaskLeftBehindIsNotWaitedFor() async throws {
        let allowance = LeftoverAllowance()
        let report = RunReport()
        let lot = ParkingLot()
        let ended = try await LeftoverAllowance.$current.withValue(allowance) {
            try await verdict(report: report) { _ in
                Task.detached {
                    await lot.park()
                }
                return 1
            }
        }
        lot.open()
        #expect(ended == .success(1))
        #expect(report.leftATaskUnfinished == false)
        #expect(allowance.waits(.forASign) == 0)
    }

    // MARK: The window

    /// Only a wait that shows nothing counts against the allowance of the check.
    @Test(arguments: WayOut.allCases)
    func aWaitThatFindsAnEscapeIsFree(_ way: WayOut) async throws {
        let giveUp = ContinuousClock.now.advanced(by: patience)
        var allowance: LeftoverAllowance
        var ended: Result<Int, VirtualTimeError>
        repeat {
            allowance = LeftoverAllowance()
            ended = try await LeftoverAllowance.$current.withValue(allowance) {
                try await verdict { _ in
                    Task {
                        await way.take()
                    }
                    return 1
                }
            }
        } while ended == .success(1) && ContinuousClock.now < giveUp
        guard case .failure(.escaped) = ended else {
            Issue.record("expected an escape, got \(ended)")
            return
        }
        #expect(allowance.waits(.forASign) == 0)
    }

    /// A run that knows of an escape waits for its other tasks out of a second
    /// allowance, and not at all once that is spent. Here they are parked, and
    /// each wait would take the whole window.
    @Test(.enabled(if: GlobalEnqueueHook.runtimeTellsOfMainActor))
    func waitingOnAfterAnEscapeHasAnAllowance() async throws {
        let allowance = LeftoverAllowance(.milliseconds(5))
        let lot = ParkingLot()
        for _ in 0 ..< 3 {
            let ended = try await LeftoverAllowance.$current.withValue(allowance) {
                try await verdict { _ in
                    Task { await lot.park() }
                    Task { await MainCounter.add() }
                    return 1
                }
            }
            #expect(ended == .failure(.escaped(at: .zero, evidence: .wentToMainActor)))
        }
        lot.open()
        #expect(allowance.waits(.afterAnEscape) == 1)
        #expect(allowance.remaining(.afterAnEscape) == .zero)
        #expect(allowance.waits(.forASign) == 0)
    }

    @Test func aDeadlockNamesTheWindowOfItsOwnRun() async throws {
        let lot = ParkingLot()
        let ended = try await verdict(graceWindow: .milliseconds(7)) { _ in
            await lot.park()
        }
        lot.open()
        guard case .failure(let error) = ended else {
            Issue.record("expected a deadlock, got \(ended)")
            return
        }
        #expect(error == .deadlock(stuckAt: .zero, waited: .milliseconds(7)))
        #expect(error.description.contains("\(Duration.milliseconds(7))"), "\(error)")
    }
}
