import Gherkin
import PropertyLawAsync
import Testing

/// What a scenario about `withJobOrders` has set up: the body of a test, and how the call around it ended.
final class OwnTestWorld {
    /// How one call of `withJobOrders` ended.
    struct Run {
        /// What it threw, in words, or nil if it passed.
        let message: String?
        let took: Duration
    }

    /// How long a body whose work comes back is run again for, before "It got stuck" is believed.
    private static let patience = Duration.seconds(60)

    private var fixture: OwnTestFixture?
    var allowsUnfinishedTasks = false
    private var last: Run?

    /// Gives the scenario its test body. A second would silently replace the first, so it fails.
    func show(_ source: String) throws {
        try expect(fixture == nil, "The scenario already has a test body.")
        fixture = try OwnTestFixture.shown(source)
    }

    /// Runs the body in the default order, and then in `seeds` others.
    func run(seeds: Int) async throws {
        let allowed = allowsUnfinishedTasks
        last = try await run { try await withJobOrders(seeds: seeds, allowsUnfinishedTasks: allowed, $0) }
    }

    /// Runs the body in the order that the last message names, and no other.
    func replay() async throws {
        let message = try requireFailure()
        guard let call = message.firstMatch(of: #/withJobOrders\(replaying: (\d+)/#), let seed = UInt64(call.1) else {
            throw StepFailure("The message names no seed:\n\(message)")
        }
        let allowed = allowsUnfinishedTasks
        last = try await run { try await withJobOrders(replaying: seed, allowsUnfinishedTasks: allowed, $0) }
    }

    func requireRun() throws -> Run {
        guard let last else {
            throw StepFailure("The test hasn't run yet: a When step comes before this.")
        }
        return last
    }

    func requireFailure() throws -> String {
        guard let message = try requireRun().message else {
            throw StepFailure("The test passed.")
        }
        return message
    }

    /// An expectation that fails in the body is recorded besides what the call throws, and belongs to the scenario's
    /// test. So it is taken for a known issue here.
    private func run(_ call: (@escaping OwnTestFixture.Body) async throws -> Void) async throws -> Run {
        guard let fixture else {
            throw StepFailure("No test body yet: \"Given the test body:\" comes before this.")
        }
        let giveUp = ContinuousClock.now.advanced(by: Self.patience)
        while true {
            let start = ContinuousClock.now
            var message: String?
            await withKnownIssue("recorded by the test body", isIntermittent: true) {
                do {
                    try await call(fixture.body)
                } catch {
                    message = "\(error)"
                }
            }
            let cameBackLate = fixture.comesBack && message?.contains("It got stuck") == true
            if !cameBackLate || ContinuousClock.now > giveUp {
                return Run(message: message, took: ContinuousClock.now - start)
            }
        }
    }
}
