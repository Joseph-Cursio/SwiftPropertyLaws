import PropertyLawKit

/// Runs an async test under many orders of its tasks, and fails on the first
/// order that breaks it.
///
/// The body runs once in the default order, in which whatever became ready
/// first goes first, and then once for each seed from 1 to `seeds`. One seed
/// is one order. Its tasks take turns on one thread, on a simulated clock: a
/// pause on `clock` takes no real time, and time moves only when every task is
/// waiting. So `try await clock.sleep(for: .milliseconds(1))` also lets
/// everything else go as far as it can.
///
///     @Test func signingOutClearsTheName() async throws {
///         try await withJobOrders { clock in
///             let session = Session()
///             async let signOut: Void = session.signOut()
///             async let refresh: Void = session.refresh {
///                 try? await clock.sleep(for: .seconds(1))
///                 return "Ada"
///             }
///             _ = await (signOut, refresh)
///             #expect(await session.name == nil)
///         }
///     }
///
/// Make everything the test uses inside the body. What is made outside keeps
/// its state from one order to the next, and a replay then starts differently.
///
/// **Start both sides of a race as tasks,** as above. A call that the body makes
/// itself, right after it has started a task, gets to its actor before that task
/// in every order. And seeds change which of the tasks that are ready goes
/// first, never which of two pauses ends first. That is up to their lengths.
///
/// **What fails.** An order fails if the body throws, if an expectation fails,
/// if the tasks get stuck, or if the body returns while a task it started is
/// still waiting for good. The rest of the orders are then not tried. The
/// error says how to run that order alone:
/// ``withJobOrders(replaying:threading:allowsUnfinishedTasks:_:)``. An
/// expectation that fails in a `Task.detached` fails the test without a seed.
///
/// **What a failure means.** With `.splitAtHops` the simulation also tries
/// orders that need two threads at once. Nobody has shown that every one of
/// them can happen on real threads. So a failure is a lead to confirm, not a
/// proof. One that remains with `.singleThreaded` needs no second thread.
///
/// **What can't be judged.** Work that leaves the simulation: `Task.sleep`,
/// `MainActor`, an actor with an executor of its own, the network, files and
/// callbacks, and `Task.yield()` once the task has called an actor. So does an
/// actor shared with a test that runs at the same time: put the two in a suite
/// with `.serialized`. The test then fails with an error that says so, and that
/// says nothing about your code. If it waits for such work for more than 100 ms,
/// the error says that it got stuck. A loop that never suspends can't be stopped,
/// and a race with no `await` in between isn't seen.
///
/// **In XCTest.** An error that the body throws always leads to the seed, and
/// so does `XCTUnwrap`. A failing `XCTAssert` does so only with the XCTest of
/// Swift 6.4 or later on Apple's platforms. Elsewhere it fails the test without
/// a seed, once for each order that breaks it, so throw instead. An `XCTSkip`
/// skips the test. `XCTExpectFailure` covers an assertion in the body only if it
/// is in the body too, with the assertion in its closure.
///
/// - Parameters:
///   - seeds: how many seeded orders to try. 0 tries only the default order.
///     200 take about 20 ms for a small test.
///   - threading: whether another task may also run where a task returns from
///     an `await` that did not wait. See `ThreadingModel`.
///   - allowsUnfinishedTasks: pass `true` if a task is meant to be waiting
///     still when the body returns. A task asleep on `clock` is cancelled, and
///     counts only if it goes on all the same. What it records after that is a
///     known issue. A `Task.detached` isn't noticed. With `true`, real work left
///     behind is noticed only until the orders have waited about a second in all
///     for such tasks, so an order that passed late can fail in a replay.
///   - body: the test. It is called once for each order.
/// - Throws: an error whose description says which order failed, why, and how
///   to run it again. `CancellationError` if the calling task is cancelled.
public func withJobOrders(
    seeds: Int = 200,
    threading: ThreadingModel = .splitAtHops,
    allowsUnfinishedTasks: Bool = false,
    _ body: @escaping @Sendable (_ clock: LawClock) async throws -> Void
) async throws {
    try await JobOrderRuns(threading: threading, allowsUnfinishedTasks: allowsUnfinishedTasks, body: body)
        .tryOrders(seeds: seeds)
}

/// Runs an async test in the one order that `seed` stands for, to look into a
/// failure that ``withJobOrders(seeds:threading:allowsUnfinishedTasks:_:)``
/// found.
///
/// Pass the same `threading` and `allowsUnfinishedTasks`, as the failure's
/// message does. A seed gives the same order only for the same code, compiler
/// and build configuration, so a change to the test or the code can move the
/// failure to another seed. Once it is fixed, go back to `seeds:`.
///
/// - Parameters:
///   - seed: the seed in the message of the failure.
///   - threading: as in the call that failed.
///   - allowsUnfinishedTasks: as in the call that failed.
///   - body: the test.
/// - Throws: as the other function does.
public func withJobOrders(
    replaying seed: UInt64,
    threading: ThreadingModel = .splitAtHops,
    allowsUnfinishedTasks: Bool = false,
    _ body: @escaping @Sendable (_ clock: LawClock) async throws -> Void
) async throws {
    try await JobOrderRuns(threading: threading, allowsUnfinishedTasks: allowsUnfinishedTasks, body: body)
        .replay(seed: seed)
}
