@testable import PropertyLawAsync
import Testing

/// A task of the run that the hook doesn't see start. It goes to Dispatch and
/// back, and then waits for the run to resume it.
private final class FirstSeenComingBack: Sendable {
    let resumedInTheRun = Latch()
    private let next: @Sendable (VirtualClock) async -> Void

    /// - Parameter next: what the task does once the run has resumed it.
    init(thenDoing next: @escaping @Sendable (VirtualClock) async -> Void) {
        self.next = next
    }

    /// Run a body that starts the task and resumes it, and returns whether it
    /// finished. While the task is outside, the body holds the run's thread, so
    /// the run can't see itself stuck.
    func verdict(
        startingWith start: @escaping @Sendable (@escaping @Sendable () async -> Void) async -> Void
    ) async throws -> Result<Bool, VirtualTimeError> {
        let away = ContinuationSlot()
        let slot = ContinuationSlot()
        return try await PropertyLawAsyncTests.verdict { [resumedInTheRun, next] clock in
            let done = Latch()
            await start {
                await away.park()
                await slot.park()
                if VirtualTimeScheduler.current != nil {
                    resumedInTheRun.set()
                }
                await next(clock)
                done.set()
            }
            await clock.settle()
            away.resumeFromOutside()
            let giveUp = ContinuousClock.now.advanced(by: patience)
            while !slot.stored.isSet, ContinuousClock.now < giveUp {
                restThisThread()
            }
            slot.resume()
            // Twice, since the task may settle as well.
            await clock.settle()
            await clock.settle()
            while !done.isSet, ContinuousClock.now < giveUp {
                restThisThread()
            }
            return done.isSet
        }
    }
}

/// Whose a task is, when the run first meets it in a misleading place.
struct TaskOwnershipTests {
    /// Ways to start a task that the hook doesn't see start.
    enum UnseenStart: String, CaseIterable, Sendable {
        case defaultActor, immediate

        func start(_ work: @escaping @Sendable () async -> Void) async {
            switch self {
            case .defaultActor: await ActorStartedWorker().start(work)
            case .immediate: startImmediately(work)
            }
        }
    }

    /// How an outside task starts a task of its own.
    enum Descent: String, CaseIterable, Sendable {
        case unstructured, child, grandchild

        func run(_ work: @escaping @Sendable () async -> Void) async {
            switch self {
            case .unstructured:
                await Task { await work() }.value

            case .child:
                await withTaskGroup(of: Void.self) { group in
                    group.addTask { await work() }
                }

            case .grandchild:
                await Task { await Task { await work() }.value }.value
            }
        }
    }

    // MARK: The run's own tasks

    /// What a task does in the run that lets the kit read its token.
    enum Showing: String, CaseIterable, Sendable {
        case startsATask, usesTheClock, goesToMainActor

        /// The last needs the main executor's hook.
        static var possible: [Self] {
            allCases.filter { $0 != .goesToMainActor || GlobalEnqueueHook.runtimeTellsOfMainActor }
        }

        func act(_ clock: VirtualClock) async {
            switch self {
            case .startsATask: await Task {}.value
            case .usesTheClock: await clock.settle()
            case .goesToMainActor: await MainCounter.add()
            }
        }
    }

    /// The hook first meets the task as it comes back from Dispatch, and takes it
    /// for an outside one. Once the run has resumed it, its token shows whose it
    /// is, and so that it was away. It doesn't leave again.
    @Test(arguments: UnseenStart.allCases, Showing.possible)
    func anOwnTaskFirstSeenComingBackIsAnEscape(_ unseen: UnseenStart, _ showing: Showing) async throws {
        guard unseen != .immediate || hasImmediateTasks else { return }
        let task = FirstSeenComingBack { await showing.act($0) }
        let ended = try await task.verdict(startingWith: unseen.start)
        #expect(ended == .failure(.escaped(at: .zero, evidence: .taskResumedFromOutside)))
        #expect(task.resumedInTheRun.isSet, "the run did not resume the task")
    }

    /// A known limit: a task that only waits never shows its token, and the run
    /// takes it for an outside one, though here it leaves a second time.
    @Test(arguments: UnseenStart.allCases)
    func anOwnTaskThatNeverShowsItselfIsTakenForAnOutsideOne(_ unseen: UnseenStart) async throws {
        guard unseen != .immediate || hasImmediateTasks else { return }
        let task = FirstSeenComingBack { _ in await pauseOutside(milliseconds: 1) }
        let ended = try await task.verdict(startingWith: unseen.start)
        #expect(ended == .success(true))
        #expect(task.resumedInTheRun.isSet, "the run did not resume the task")
    }

    /// The run has never met the task, which starts another one while it is
    /// outside.
    @Test(arguments: UnseenStart.allCases)
    func anOwnTaskAtWorkOutsideTheRunIsAnEscape(_ unseen: UnseenStart) async throws {
        guard unseen != .immediate || hasImmediateTasks else { return }
        let away = ContinuationSlot()
        let ended = try await verdict { clock in
            let done = Latch()
            await unseen.start {
                await away.park()
                await Task {}.value
                done.set()
            }
            await clock.settle()
            away.resumeFromOutside()
            let giveUp = ContinuousClock.now.advanced(by: patience)
            while !done.isSet, ContinuousClock.now < giveUp {
                restThisThread()
            }
            return done.isSet
        }
        #expect(ended == .failure(.escaped(at: .zero, evidence: .taskResumedFromOutside)))
    }

    /// An outside task is the first to enqueue a task of the run's that never
    /// left it. That makes it neither an escape nor the outside task's, so if it
    /// does leave, the run says so.
    @Test(arguments: [false, true])
    func anOwnTaskResumedByAnOutsideOneIsStillTheRuns(leaves: Bool) async throws {
        let outsideSlot = ContinuationSlot()
        let ownSlot = ContinuationSlot()
        let away = ContinuationSlot()
        let outside = Task.detached {
            await outsideSlot.park()
            ownSlot.resume()
        }
        #expect(try await outsideSlot.stored.isSet(within: patience))
        let ended = try await verdict { clock in
            let done = Latch()
            await ActorStartedWorker().start {
                await ownSlot.park()
                await Task {}.value
                if leaves {
                    await away.park()
                }
                done.set()
            }
            await clock.settle()
            outsideSlot.resume()
            let giveUp = ContinuousClock.now.advanced(by: patience)
            while leaves, !away.stored.isSet, ContinuousClock.now < giveUp {
                await yieldAndRest()
            }
            away.resumeFromOutside()
            while !done.isSet, ContinuousClock.now < giveUp {
                await yieldAndRest()
            }
            return done.isSet
        }
        await outside.value
        if leaves {
            #expect(ended == .failure(.escaped(at: .zero, evidence: .taskResumedFromOutside)))
        } else {
            #expect(ended == .success(true))
        }
    }

    // MARK: Tasks of outside tasks

    /// The run resumes an outside task, which then starts one of its own on the
    /// run's thread. That one goes to Dispatch. `older` is whether the outside
    /// task is older than the run, which its ID shows, or newer, which the
    /// registry knows.
    @Test(arguments: Descent.allCases, [true, false])
    func aTaskStartedByAnOutsideTaskIsNotTheRuns(_ descent: Descent, older: Bool) async throws {
        let outside = ResumedByTheRun {
            await descent.run { await pauseOutside(milliseconds: 2) }
        }
        let ended = try await outside.verdict(beforeTheRun: older) { work in
            Task.detached { await work() }
        }
        #expect(ended == .success(true), "\(ended)")
        #expect(outside.resumedInTheRun.isSet, "the run did not resume the outside task")
    }

    /// Two runs going on at once. The older one resumes a task of the newer
    /// one's, which starts another, and that goes to Dispatch. Only the newer
    /// run's work has left it.
    @Test func aTaskStartedByAnotherLiveRunsTaskIsNotTheRuns() async throws {
        let olderIsRunning = Latch()
        let slot = ContinuationSlot()
        let childIsDone = Latch()
        async let older = verdict { _ in
            olderIsRunning.set()
            let giveUp = ContinuousClock.now.advanced(by: patience)
            while !slot.stored.isSet, ContinuousClock.now < giveUp {
                restThisThread()
            }
            slot.resume()
            while !childIsDone.isSet, ContinuousClock.now < giveUp {
                await yieldAndRest()
            }
            return childIsDone.isSet
        }
        #expect(try await olderIsRunning.isSet(within: patience))
        let newer = try await verdict { clock in
            Task {
                await slot.park()
                Task {
                    await pauseOutside(milliseconds: 2)
                    childIsDone.set()
                }
            }
            await clock.settle()
            let giveUp = ContinuousClock.now.advanced(by: patience)
            while !childIsDone.isSet, ContinuousClock.now < giveUp {
                restThisThread()
            }
            return childIsDone.isSet
        }
        #expect(newer == .failure(.escaped(at: .zero, evidence: .sharedWithAnotherRun)))
        #expect(try await older == .success(true))
    }
}
