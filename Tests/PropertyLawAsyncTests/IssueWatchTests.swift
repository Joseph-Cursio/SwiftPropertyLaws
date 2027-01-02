@testable import PropertyLawAsync
import Testing

/// Which of the issues recorded in a run count as failures of it.
struct IssueWatchTests {
    /// Without a `withKnownIssue` of the test's own, so that the failure would
    /// show if the matcher kept it.
    @Test func whatIsRecordedStillCountsAgainstTheTest() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders(seeds: 0) { _ in Issue.record("lost") }
        }
        #expect(ended.issues.count == 1)
        #expect(ended.reason?.hasPrefix("lost at ") == true)
    }

    @Test func anIssueWithoutWordsIsNamed() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders(seeds: 0) { _ in Issue.record() }
        }
        #expect(ended.reason?.hasPrefix("An assertion failed at ") == true)
    }

    #if compiler(>=6.3)
    @Test func aWarningFailsNothing() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders(seeds: 2) { _ in Issue.record("odd", severity: .warning) }
        }
        #expect(ended.error == nil)
        #expect(ended.issues.count == 3)
    }
    #endif

    /// The body says itself that the failure is known.
    @Test func anIssueKnownInsideTheBodyFailsNothing() async throws {
        try await withJobOrders { _ in
            let last = await LastWriter.race()
            withKnownIssue(isIntermittent: true) { #expect(last == 2) }
        }
    }

    /// The whole call is marked as known: the expectation, and the error that
    /// tells of it.
    @Test func anIssueKnownAroundTheCallIsCaught() async {
        await withKnownIssue {
            try await withJobOrders { _ in
                let last = await LastWriter.race()
                #expect(last == 2)
            }
        }
    }

    /// Nobody waits for the task, but its work is part of the test.
    @Test func anExpectationInATaskNobodyWaitsForCounts() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders(seeds: 0) { _ in
                Task { Issue.record("in a task nobody waits for") }
            }
        }
        #expect(ended.reason?.hasPrefix("in a task nobody waits for at ") == true)
    }

    // MARK: Winding up

    /// The timeout would come in an hour. It is woken early only because the
    /// body is done, and `try?` hides that.
    @Test func aTimeoutWokenAtTheEndFailsNothing() async throws {
        try await withJobOrders(seeds: 2) { clock in
            Task {
                try? await clock.sleep(for: .seconds(3_600))
                Issue.record("timed out")
            }
        }
    }

    /// The same for a body that is stopped: what is recorded after it got stuck
    /// is not the reason.
    @Test func whatABodyRecordsAsItIsStoppedIsNotTheReason() async {
        let ended = await OwnTestOutcome {
            try await withJobOrders(seeds: 0) { _ in
                let (stream, continuation) = AsyncStream.makeStream(of: Int.self)
                for await _ in stream { Issue.record("Nothing was sent.") }
                #expect(Task.isCancelled == false, "woken by the cancellation")
                continuation.finish()
            }
        }
        #expect(ended.reason?.hasPrefix("It got stuck, ") == true)
        #expect(ended.issues.isEmpty)
    }

    @Test func aRunSaysWhenItIsWoundUp() async throws {
        let calm = RunReport()
        _ = try await verdict(report: calm) { clock in try? await clock.sleep(for: .seconds(1)) }
        #expect(calm.isWindingUp == false)

        let woken = RunReport()
        _ = try await verdict(report: woken) { clock in
            _ = Task { try await clock.sleep(for: .seconds(1)) }
        }
        #expect(woken.isWindingUp)
    }
}
