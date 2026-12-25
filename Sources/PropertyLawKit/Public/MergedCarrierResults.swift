/// Folds one `CheckResult` per law out of many per-carrier runs.
///
/// Keyed on `protocolLaw` and ordered by first appearance, so the merged output
/// reads in the same order a single run of the suite would.
///
/// A merged result says two kinds of thing. **What was found** — the outcome,
/// tier, seed and shrinking — is one carrier's, taken whole, because a
/// counterexample under another carrier's tier or seed describes a run that
/// never happened. **How much was checked** — trials, applications, pairs,
/// near-misses, coverage hints — is the total over every carrier.
struct MergedCarrierResults {
    private var order: [String] = []
    private var byLaw: [String: CheckResult] = [:]
    private var carriersVisited = 0
    private let spaceSize: Int
    private let enforcement: EnforcementMode

    /// Whether some carrier failed a law in a way that will throw. A failure
    /// that only warns doesn't end the walk: it would hide a real one on a
    /// carrier not yet reached, and the check would pass.
    private(set) var willThrow = false

    init(spaceSize: Int, enforcement: EnforcementMode = .default) {
        self.spaceSize = spaceSize
        self.enforcement = enforcement
    }

    mutating func absorb(_ results: [CheckResult], carrier: String) {
        carriersVisited += 1
        for result in results {
            willThrow = willThrow || (result.isViolation && enforcement.shouldThrow(for: result.tier))
            let attributed = attributing(result, to: carrier)
            if let running = byLaw[result.protocolLaw] {
                byLaw[result.protocolLaw] = merging(running, attributed)
            } else {
                order.append(result.protocolLaw)
                byLaw[result.protocolLaw] = attributed
            }
        }
    }

    /// Of two equal findings the earlier is kept, whose carrier is the smaller. But a
    /// failure that refuted the law replaces one that only refused to check it.
    private func merging(_ running: CheckResult, _ next: CheckResult) -> CheckResult {
        let refutesAtLast = running.isViolation && running.neverRan && !next.neverRan
            && weight(of: next) == weight(of: running)
        let takesNext = weight(of: next) > weight(of: running) || refutesAtLast
        var merged = takesNext ? next : running
        merged.trials = running.trials + next.trials
        merged.applications = total(running.applications, next.applications, by: +)
        merged.pairedDraws = totalPairs(running, next)
        // A report prints only the first few, so those of the carrier it is about lead.
        merged.nearMisses = takesNext
            ? total(next.nearMisses, running.nearMisses, by: +)
            : total(running.nearMisses, next.nearMisses, by: +)
        merged.coverageHints = total(running.coverageHints, next.coverageHints) {
            CoverageHints(
                inputClasses: $0.inputClasses.merging($1.inputClasses, uniquingKeysWith: +),
                boundaryHits: $0.boundaryHits.merging($1.boundaryHits, uniquingKeysWith: +)
            )
        }
        return merged
    }

    /// `applications` counts among the pairs when draws are pooled and among the
    /// trials when they are not. A suite can pool for one carrier and walk
    /// another, and then each unpooled trial counts as a pair; left out, a law
    /// could apply more often than the pairs it is reported to have compared.
    private func totalPairs(_ running: CheckResult, _ next: CheckResult) -> PairedDraws? {
        guard running.pairedDraws != nil || next.pairedDraws != nil else { return nil }
        let runningPairs = running.pairedDraws ?? PairedDraws(draws: running.trials, pairs: running.trials)
        let nextPairs = next.pairedDraws ?? PairedDraws(draws: next.trials, pairs: next.trials)
        return PairedDraws(draws: runningPairs.draws + nextPairs.draws, pairs: runningPairs.pairs + nextPairs.pairs)
    }

    /// `nil` means a law doesn't track the thing, so it adds nothing to a total.
    private func total<Count>(_ running: Count?, _ next: Count?, by add: (Count, Count) -> Count) -> Count? {
        guard let running, let next else { return running ?? next }
        return add(running, next)
    }

    /// Which of two findings the merged result reports. A law's tier can differ
    /// between carriers, and the walk goes on past a warning, so a Strict failure
    /// has to replace an earlier warning or it would never be thrown.
    private func weight(of result: CheckResult) -> Int {
        switch (result.outcome, result.tier) {
        case (.failed, .strict): 4
        case (.failed, .conventional): 3
        case (.failed, .heuristic): 2
        case (.expectedViolation, _): 1
        case (.passed, _), (.suppressed, _): 0
        }
    }

    /// Name the carrier in the counterexample. The address is what makes the
    /// case reproducible; the law's own text is what explains it.
    ///
    /// The merged coverage counts carriers, which are always walked. Whether the
    /// inputs drawn for each were random is a separate question, and decides
    /// whether the merged result has a seed worth printing.
    private func attributing(_ result: CheckResult, to carrier: String) -> CheckResult {
        var attributed = result.naming(carrier: carrier)
        attributed.failurePosition = result.isViolation ? carriersVisited : nil
        attributed.caseSelection = result.isDeterministicWalk ? .walked : .walkedCarriers
        return attributed
    }

    /// A walk that will throw stopped early, so a law that had passed was not checked
    /// for every carrier, and is left out. `coverage` can't show it: it counts
    /// carriers, and a check that threw on the last one kept later checks from running.
    func assembled() -> [CheckResult] {
        order.compactMap { name in
            guard var result = byLaw[name], !(willThrow && result.outcome == .passed) else { return nil }
            result.coverage = SpaceCoverage(casesRun: carriersVisited, spaceSize: spaceSize)
            return result
        }
    }
}
