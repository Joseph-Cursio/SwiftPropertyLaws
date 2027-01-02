import PropertyLawKit
import Testing

/// The runs behind ``withJobOrders(seeds:threading:allowsUnfinishedTasks:_:)``:
/// one of `body` for each order, until one fails.
struct JobOrderRuns {
    let threading: ThreadingModel
    let allowsUnfinishedTasks: Bool
    /// A test's own, to try what happens when it is taken.
    var hook = GlobalEnqueueHook.shared
    let body: @Sendable (LawClock) async throws -> Void

    /// The default order, then seeds 1 to `seeds`. The runs share one allowance
    /// for tasks left behind: with tasks that are meant to stay, each run would
    /// otherwise wait out the whole grace window.
    func tryOrders(seeds: Int) async throws {
        guard seeds >= 0 else { throw NegativeSeedCount(seeds: seeds) }
        try await LeftoverAllowance.$current.withValue(LeftoverAllowance()) {
            try await tryOrder(.fifo, passedBefore: 0)
            // Counted, not listed: a list of a million seeds takes longer to
            // make than the first run.
            for index in 0 ..< seeds {
                try await tryOrder(.seeded(UInt64(index) + 1), passedBefore: index + 1)
            }
        }
    }

    func replay(seed: UInt64) async throws {
        try await tryOrder(.seeded(seed), passedBefore: 0)
    }

    private func tryOrder(_ order: JobOrder, passedBefore: Int) async throws {
        try Task.checkCancellation()
        let report = RunReport()
        let issues = IssueWatch(during: report)
        let result = await issues.watch { await run(order, report) }
        // Whatever a cancelled run came to, cancelling it may be the cause.
        try Task.checkCancellation()
        guard let cause = try cause(of: result, issues.first, report) else { return }
        throw JobOrderFailure(
            order: order,
            passedBefore: passedBefore,
            threading: threading,
            allowsUnfinishedTasks: allowsUnfinishedTasks,
            cause: cause
        )
    }

    private func run(_ order: JobOrder, _ report: RunReport) async -> Result<Void, any Error> {
        let cancellation = RunCancellation()
        do {
            try await withTaskCancellationHandler {
                try await runInVirtualTime(
                    order: order,
                    threading: threading,
                    onlyTasksHop: true,
                    cancellation: cancellation,
                    report: report,
                    hook: hook
                ) { clock in
                    try await body(LawClock(clock))
                }
            } onCancel: {
                cancellation.request()
            }
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// Why a run failed, or `nil` if it didn't. A run inside it comes first, as
    /// what the body made of the refusal explains nothing. Then the run's own
    /// error, as what the body did is no verdict. Then an issue, with the error that
    /// the body threw, unless that one is only how `#require` ends the test. A skip
    /// is thrown on as it is.
    private func cause(
        of result: Result<Void, any Error>,
        _ issue: String?,
        _ report: RunReport
    ) throws -> JobOrderFailure.Cause? {
        if report.refusedANestedRun { return .run(.nestedRun) }
        switch result {
        case .failure(let error as VirtualTimeError):
            return .run(error)

        case .failure(let error):
            guard let issue else {
                if Self.skipsTheTest(error) { throw error }
                return .thrown(error)
            }
            return .recorded(issue, andThrown: error is ExpectationFailedError ? nil : error)

        case .success:
            if let issue { return .recorded(issue, andThrown: nil) }
            return report.leftATaskUnfinished && !allowsUnfinishedTasks ? .unfinishedTask : nil
        }
    }

    /// Whether `error` is an `XCTSkip`. XCTest skips the test only if that arrives
    /// unwrapped. Known by its name, because this library doesn't link XCTest. What
    /// `Test.cancel` throws needs no such care, as it cancels the task too.
    private static func skipsTheTest(_ error: any Error) -> Bool {
        String(reflecting: type(of: error)) == "XCTest.XCTSkip"
    }
}
