import Foundation
import Testing

/// The warnings a law check records. The matcher may run on whichever thread recorded the issue.
final class IssueLog: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []

    var messages: [String] {
        lock.withLock { recorded }
    }

    /// Whether `issue` is one the kit records for a law that failed without throwing.
    func collect(_ issue: Issue) -> Bool {
        #if compiler(>=6.3)
        guard issue.severity == .warning else {
            return false
        }
        #else
        guard case .unconditional = issue.kind else {
            return false
        }
        #endif
        let message = issue.comments.map(\.rawValue).joined(separator: "\n")
        lock.withLock { recorded.append(message) }
        return true
    }
}
