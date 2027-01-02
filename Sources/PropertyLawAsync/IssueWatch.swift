import Foundation
import Testing

/// Sees the failures that are recorded in its scope and not thrown, by
/// `#expect`, say, and lets them through to the test they belong to.
///
/// Uses Swift Testing's public `withKnownIssue`, whose matcher is shown every
/// issue that no `withKnownIssue` inside the scope has taken. A `false` from it
/// means that the issue counts as usual.
final class IssueWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var noted: String?
    private let report: RunReport

    /// - Parameter report: says when the run is being ended by force. A task
    ///   asleep on the clock then wakes early, so a timeout written with `try?`
    ///   would fail correct code. What is recorded from then on is a known issue.
    init(during report: RunReport) {
        self.report = report
    }

    /// The first failure, in words.
    var first: String? {
        lock.lock()
        defer { lock.unlock() }
        return noted
    }

    func watch(_ run: () async -> Result<Void, any Error>) async -> Result<Void, any Error> {
        var result = Result<Void, any Error>.success(())
        await withKnownIssue(
            "recorded after the body had returned or been stopped, while withJobOrders ended its tasks",
            isIntermittent: true
        ) {
            result = await run()
        } matching: { issue in
            if self.report.isWindingUp { return true }
            self.note(issue)
            return false
        }
        return result
    }

    private func note(_ issue: Issue) {
        #if compiler(>=6.3)
        guard issue.isFailure else { return }
        #endif
        let text = Self.describe(issue)
        lock.lock()
        noted = noted ?? text
        lock.unlock()
    }

    /// What failed, what the test says about it, and where.
    private static func describe(_ issue: Issue) -> String {
        var parts = issue.comments.map(\.rawValue)
        if case .unconditional = issue.kind {
            // Its kind says only that an issue was recorded.
            if parts.isEmpty { parts = ["An assertion failed"] }
        } else {
            parts.insert("\(issue.kind)", at: 0)
        }
        return parts.joined(separator: ": ") + (issue.sourceLocation.map { " at \($0)" } ?? "")
    }
}
