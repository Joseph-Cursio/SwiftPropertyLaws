import Foundation

/// Single source of truth for protocol law check output formatting (PRD §4.6, §4.7).
///
/// Every result includes its strictness tier, the trial budget, the replayable
/// seed, and the "empirical evidence, not a proof" disclaimer. M5's confidence-
/// reporting upgrade adds optional near-miss and coverage blocks that surface
/// only when the per-law check populated them — preserving the §4.6 contract
/// where `nil` means "this law/backend doesn't track" and `[]` /  empty
/// counts mean "tracked but found none".
package enum ViolationFormatter {
    static func format(_ result: CheckResult) -> String {
        format(result, deterministicHashing: processHasDeterministicHashing)
    }

    /// Whether this process runs with `SWIFT_DETERMINISTIC_HASHING=1`. Read
    /// once: the standard library fixes its hashing seed at launch, so a
    /// later change to the variable would not change what a replay does.
    package static let processHasDeterministicHashing = hasDeterministicHashing(ProcessInfo.processInfo.environment)

    /// Whether `environment` turns deterministic hashing on: only the exact
    /// value `"1"` does, as the standard library reads it.
    static func hasDeterministicHashing(_ environment: [String: String]) -> Bool {
        environment["SWIFT_DETERMINISTIC_HASHING"] == "1"
    }

    /// `deterministicHashing` is the test seam for the replay line's hashing
    /// note; production passes ``processHasDeterministicHashing``.
    static func format(_ result: CheckResult, deterministicHashing: Bool) -> String {
        var lines: [String] = []
        lines.append(headerLine(result))
        if let outcomeBody = outcomeBodyLines(result.outcome) {
            lines.append(contentsOf: outcomeBody)
        }
        if let nearMissBody = nearMissLines(result.nearMisses) {
            lines.append(contentsOf: nearMissBody)
        }
        if let coverageBody = coverageLines(result.coverageHints) {
            lines.append(contentsOf: coverageBody)
        }
        // A law that never ran had no chance to apply, and used no seed.
        if !result.neverRan, let applicationLine = applicationLine(result) {
            lines.append(applicationLine)
        }
        // A walk consumes no randomness, so printing a seed for one would offer
        // a replay handle that means nothing. It replays from its own space.
        // Coverage alone does not make a walk: cases drawn from a space have it too.
        if result.isDeterministicWalk {
            lines.append("  Deterministic walk — replays from the space, not a seed.")
        } else if !result.neverRan {
            lines.append(replayLine(result, deterministicHashing: deterministicHashing))
        }
        lines.append("  (Empirical evidence, not a proof.)")
        return lines.joined(separator: "\n")
    }

    /// The seed line. A FIFO result split at hops (`environment.scheduling`
    /// and `environment.threading` both `nil`, which covers every law outside
    /// virtual time) prints exactly what it always has. Otherwise it names the
    /// strategy and the threading model it ran under, since the seed replays
    /// only under them. A seeded one also warns when hashing is randomised:
    /// `Dictionary` and `Set` then iterate in a per-process order a schedule
    /// seed cannot pin.
    private static func replayLine(_ result: CheckResult, deterministicHashing: Bool) -> String {
        let line = "  Replay with seed: \(result.seed.description)"
        let scheduling = result.environment.scheduling
        var named: [String] = []
        if let scheduling {
            named.append("scheduling: \(scheduling)")
        }
        if let threading = result.environment.threading {
            named.append("threading: \(threading)")
        }
        guard !named.isEmpty else { return line }
        let hashingNote = scheduling == nil ? "" : hashingNote(deterministicHashing: deterministicHashing)
        return line + " (" + named.joined(separator: "; ") + hashingNote + ")"
    }

    /// What a seed that picks an order of jobs can't pin: the order in which a
    /// `Dictionary` or `Set` is iterated. Empty where hashing is the same each
    /// time. `PropertyLawAsync` ends its own replay line with it too.
    package static func hashingNote(deterministicHashing: Bool) -> String {
        deterministicHashing
            ? ""
            : "; SWIFT_DETERMINISTIC_HASHING is not set to 1, so a replay may differ "
                + "if the code under test iterates a Dictionary or Set"
    }

    private static func headerLine(_ result: CheckResult) -> String {
        let glyph: String
        switch result.outcome {
        case .passed: glyph = "✓"
        case .failed: glyph = "✗"
        case .suppressed: glyph = "…"
        case .expectedViolation: glyph = "⊘"
        }
        return "\(glyph) \(result.protocolLaw)  "
            + "[\(result.tier.rawValue.capitalized), \(extentDescription(result))]"
    }

    /// What the run actually covered. A law sampled from a generator can only
    /// report how many draws it made. One sampled from a space adds how many
    /// different cases they reached, and a walk gives its position, since its
    /// cases have an order.
    private static func extentDescription(_ result: CheckResult) -> String {
        if let pooled = result.pairedDraws {
            return "\(pooled.draws) draws, \(pooled.pairs) pairs compared"
        }
        guard let coverage = result.coverage else { return "\(result.trials) trials" }
        let size = coverage.spaceSize == .max ? "at least \(Int.max)" : "\(coverage.spaceSize)"
        if result.caseSelection == .drawn {
            return "\(result.trials) trials, \(coverage.casesRun) of \(size) cases drawn"
        }
        let walked = coverage.isComplete
            ? "walked all \(coverage.spaceSize) cases"
            : "walked \(coverage.casesRun) of \(size) cases"
        guard result.isViolation else { return walked }
        let position = result.failurePosition ?? coverage.casesRun
        let failed = "failed at case \(position) of \(size)"
        return position < coverage.casesRun ? "\(failed), \(walked)" : failed
    }

    private static func outcomeBodyLines(_ outcome: CheckResult.Outcome) -> [String]? {
        switch outcome {
        case .passed:
            return nil

        case .failed(let counterexample):
            return ["  Counterexample: \(counterexample)"]

        case .suppressed(let reason):
            return ["  Suppressed: \(reason)"]

        case let .expectedViolation(reason, counterexample):
            return [
                "  Expected violation: \(reason)",
                "  Counterexample: \(counterexample)",
            ]
        }
    }

    /// Render up to a small cap of near-miss entries. Skipped entirely when
    /// `nearMisses == nil` (the law doesn't track them) and rendered as a
    /// "no near-misses" line when the kit tracked but found none.
    static func nearMissLines(_ nearMisses: [String]?) -> [String]? {
        guard let nearMisses else { return nil }
        if nearMisses.isEmpty {
            return ["  Near-misses: none."]
        }
        let cap = 5
        var lines: [String] = ["  Near-misses (\(nearMisses.count)):"]
        for entry in nearMisses.prefix(cap) {
            lines.append("    - \(entry)")
        }
        if nearMisses.count > cap {
            lines.append("    … \(nearMisses.count - cap) more")
        }
        return lines
    }

    /// A conditional law's application count. `nil` — every unconditional law —
    /// prints nothing, because the question does not apply. Zero prints the
    /// sentence a reader most needs, since the result above it says `passed`.
    private static func applicationLine(_ result: CheckResult) -> String? {
        guard let applications = result.applications else { return nil }
        guard applications > 0 else {
            return "  Applied: never — the antecedent did not fire, so this pass tested nothing."
        }
        // Pooled, the count is among pairs (or the chains they form), not trials.
        if let pooled = result.pairedDraws {
            return "  Applied: \(applications) times among \(pooled.pairs) pairs."
        }
        return "  Applied: \(applications) of \(result.trials)."
    }

    private static func coverageLines(_ coverageHints: CoverageHints?) -> [String]? {
        guard let coverageHints else { return nil }
        let classes = formatBuckets(coverageHints.inputClasses)
        let boundaries = formatBuckets(coverageHints.boundaryHits)
        return ["  Coverage: classes=\(classes), boundaries=\(boundaries)"]
    }

    static func formatBuckets(_ buckets: [String: Int]) -> String {
        if buckets.isEmpty { return "{}" }
        // Sorted by key for stable output across runs.
        let parts = buckets
            .sorted { $0.key < $1.key }
            .map { "\($0.key): \($0.value)" }
        return "{\(parts.joined(separator: ", "))}"
    }
}
