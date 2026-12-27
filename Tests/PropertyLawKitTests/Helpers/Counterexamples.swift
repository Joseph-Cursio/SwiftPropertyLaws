@testable import PropertyLawKit

/// The counterexample of each law that failed in `check`, by the law's name.
func counterexamples(_ check: () async throws -> [CheckResult]) async throws -> [String: String] {
    let results: [CheckResult]
    do {
        results = try await check()
    } catch let violation as PropertyLawViolation {
        results = violation.results
    }
    var found: [String: String] = [:]
    for result in results {
        if case .failed(let counterexample) = result.outcome { found[result.protocolLaw] = counterexample }
    }
    return found
}
