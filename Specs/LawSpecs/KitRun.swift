import Gherkin
import PropertyLawKit
import Testing

/// What one law check did.
struct KitRun {
    /// Every law's result, unless the check threw: then the kit gives only what `violations` holds.
    let results: [CheckResult]?
    /// The laws the check threw for.
    let violations: [CheckResult]
    /// What the check threw, if it wasn't for a law that failed.
    let otherError: (any Error)?
    /// The laws the check reported to Swift Testing without throwing, each as the kit's message. Swift Testing counts
    /// them as warnings from Swift 6.3, and as failures before.
    let warnings: [String]

    init(of check: () async throws -> [CheckResult]) async {
        let log = IssueLog()
        var returned: [CheckResult]?
        var broken: [CheckResult] = []
        var other: (any Error)?
        await withKnownIssue("recorded by the law check", isIntermittent: true) {
            do {
                returned = try await check()
            } catch let violation as PropertyLawViolation {
                broken = violation.results
            } catch {
                other = error
            }
        } matching: { issue in
            log.collect(issue)
        }
        results = returned
        violations = broken
        otherError = other
        warnings = log.messages
    }

    /// The results the check gave, or a failure that says why there are none.
    func requireResults() throws -> [CheckResult] {
        if let results {
            return results
        }
        throw StepFailure("The check threw \(thrown ?? "nothing"), so it returned no results.")
    }

    /// What the check threw, in words, or nil if it threw nothing.
    var thrown: String? {
        if let otherError {
            return String(describing: otherError)
        }
        return violations.isEmpty ? nil : "for \(violations.map(\.protocolLaw).joined(separator: ", "))"
    }
}
