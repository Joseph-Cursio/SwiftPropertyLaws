import Foundation
@testable import PropertyLawAsync
import Testing

/// What a test that used `withJobOrders` would have shown: the error it threw,
/// and the issues it recorded on the way.
struct OwnTestOutcome {
    private final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var texts: [String] = []

        var all: [String] {
            lock.lock()
            defer { lock.unlock() }
            return texts
        }

        func add(_ issue: Issue) {
            lock.lock()
            texts.append("\(issue)")
            lock.unlock()
        }
    }

    let error: (any Error)?
    /// The issues that would have failed the test. Not the known ones.
    let issues: [String]

    var message: String? { error.map { "\($0)" } }

    /// The message's line with the reason.
    var reason: String? {
        message?.split(separator: "\n").dropFirst().first.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// The seed of the order that failed.
    var seed: UInt64? {
        guard case .seeded(let seed) = (error as? JobOrderFailure)?.order else { return nil }
        return seed
    }

    init(of test: () async throws -> Void) async {
        let log = Log()
        var caught: (any Error)?
        await withKnownIssue("expected by the test of withJobOrders", isIntermittent: true) {
            do {
                try await test()
            } catch {
                caught = error
            }
        } matching: { issue in
            log.add(issue)
            return true
        }
        error = caught
        issues = log.all
    }
}
