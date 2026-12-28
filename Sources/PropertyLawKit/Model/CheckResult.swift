/// The extent of a pooled run: how many values it drew, and how many pairs of
/// them it compared. A failing run stops at the draw that completed the
/// refuting pair, so both describe how far it got.
public struct PairedDraws: Sendable, Hashable {
    public let draws: Int
    public let pairs: Int

    public init(draws: Int, pairs: Int) {
        self.draws = draws
        self.pairs = pairs
    }
}

public struct CoverageHints: Sendable, Hashable {
    public let inputClasses: [String: Int]
    public let boundaryHits: [String: Int]

    public init(inputClasses: [String: Int], boundaryHits: [String: Int]) {
        self.inputClasses = inputClasses
        self.boundaryHits = boundaryHits
    }
}

public struct CheckResult: Sendable, Hashable {
    public enum Outcome: Sendable, Hashable {
        case passed
        case failed(counterexample: String)

        /// The check was skipped under a `.skip` suppression. `trials` will be 0.
        case suppressed(reason: String)

        /// The check failed, but a `.intentionalViolation` suppression matched —
        /// the failure is the documented design and not a regression.
        case expectedViolation(reason: String, counterexample: String)
    }

    public internal(set) var protocolLaw: String
    public internal(set) var tier: StrictnessTier
    public internal(set) var trials: Int
    public internal(set) var seed: Seed
    public internal(set) var environment: Environment
    public internal(set) var outcome: Outcome

    /// Inputs that came close to violating the law.
    /// Per PRD §4.6: `nil` means the backend doesn't track near-misses (distinct from `[]`).
    /// M1's loop doesn't track near-misses; field is always `nil` until M5.
    public internal(set) var nearMisses: [String]?

    /// Distribution / boundary metadata. Reserved; see PRD §4.6. M1 always reports `nil`.
    public internal(set) var coverageHints: CoverageHints?

    /// The pre-shrink counterexample, when shrinking reduced a `.failed` to a
    /// smaller still-failing input (v2.4). `outcome`'s `counterexample` always
    /// holds the *minimal* form; `shrunkFrom` holds the original first-failing
    /// form. `nil` when no shrinking happened (`shrinkSteps == 0`).
    public internal(set) var shrunkFrom: String?

    /// Number of shrink steps applied to reach the minimal counterexample
    /// (v2.4). `0` when the law supplied no shrinker, the carrier isn't
    /// shrinkable, or the first failing input was already minimal.
    public internal(set) var shrinkSteps: Int

    /// How much of a bounded input space this check walked (Slice 1 of the
    /// enumeration work). `nil` — the case for every law that draws from a
    /// generator — means the check does not know its input space, which is
    /// distinct from knowing it and having covered none of it. See
    /// ``SpaceCoverage``.
    public internal(set) var coverage: SpaceCoverage?

    /// How the cases `coverage` counts were chosen, which `coverage` alone does
    /// not say. Means nothing when `coverage` is `nil`. See ``CaseSelection``.
    var caseSelection = CaseSelection.walked

    /// Whether the law was skipped, or refused for a budget of no trials. A
    /// refused law is a failure, and nothing refuted it. `trials` can't tell:
    /// `checkEveryCarrier` adds up every carrier's. There, this is about the
    /// carrier that `outcome` comes from.
    public internal(set) var neverRan = false

    /// Whether this failure, or expected violation, only says that the law never
    /// met its condition. `applications` can't tell once `checkEveryCarrier` has
    /// added up every carrier's. Kept only inside a `checkEveryCarrier` suite.
    var neverApplied = false

    /// The case that failed, when the walk went on past it: `checkEveryCarrier`
    /// does for a failure that only warns, and `coverage` then counts further
    /// than the failure. `nil` when the walk stopped where it failed.
    var failurePosition: Int?

    /// Whether a warning for this failure has already been recorded. Set only
    /// inside a `checkEveryCarrier` suite, so that the walk doesn't repeat it.
    var isWarnedAbout = false

    /// How many times a **conditional** law's antecedent fired. Shrinking a
    /// failure runs the law again on smaller values, which isn't counted.
    ///
    /// `nil` — the case for every unconditional law — means the question does
    /// not apply, not that the answer is zero. A law written
    /// `!(antecedent) || consequent` returns `true` whenever the antecedent
    /// fails, so a run that never reached the case reports a pass; this is the
    /// number that says whether that happened.
    ///
    /// **It is a floor, not a verdict.** Zero means the law tested nothing. A
    /// small non-zero number means the law applied, and says nothing about
    /// whether it applied to a case that could have refuted it — measured on a
    /// non-transitive `==` over a 100-value domain, the antecedent fired twice
    /// per thousand trials and the refuting configuration zero times. Reported
    /// rather than enforced for that reason, following the same discipline as
    /// ``SpaceCoverage``: surface the fact, do not fabricate a verdict.
    public internal(set) var applications: Int?

    /// How a law that pooled its draws paired them (``EqualValuePairing``).
    ///
    /// `nil` — every result whose trials drew their own values — means the law
    /// did not pool. When it did, `trials` counts **draws** rather than
    /// property evaluations, because a pool of 1 000 draws makes 499 500 pairs
    /// and `applications` counts among the pairs.
    public internal(set) var pairedDraws: PairedDraws?

    public init(
        protocolLaw: String,
        tier: StrictnessTier,
        trials: Int,
        seed: Seed,
        environment: Environment,
        outcome: Outcome,
        nearMisses: [String]? = nil,
        coverageHints: CoverageHints? = nil,
        shrunkFrom: String? = nil,
        shrinkSteps: Int = 0,
        coverage: SpaceCoverage? = nil,
        applications: Int? = nil,
        pairedDraws: PairedDraws? = nil
    ) {
        self.protocolLaw = protocolLaw
        self.tier = tier
        self.trials = trials
        self.seed = seed
        self.environment = environment
        self.outcome = outcome
        self.nearMisses = nearMisses
        self.coverageHints = coverageHints
        self.shrunkFrom = shrunkFrom
        self.shrinkSteps = shrinkSteps
        self.coverage = coverage
        self.applications = applications
        self.pairedDraws = pairedDraws
    }

    /// The same finding with the carrier it was made on in front of its counterexample.
    func naming(carrier: String) -> Self {
        var named = self
        switch outcome {
        case .failed(let counterexample):
            named.outcome = .failed(counterexample: "\(carrier) — \(counterexample)")

        case let .expectedViolation(reason, counterexample):
            named.outcome = .expectedViolation(reason: reason, counterexample: "\(carrier) — \(counterexample)")

        case .passed, .suppressed:
            break
        }
        named.nearMisses = nearMisses?.map { "\(carrier) — \($0)" }
        return named
    }

    /// Whether this is a failure, or an expected violation, without a
    /// counterexample to the law: the law was refused, or never applied.
    var refutesNothing: Bool {
        neverApplied || (isViolation && neverRan)
    }

    public var isViolation: Bool {
        if case .failed = outcome { return true }
        return false
    }

    public var counterexample: String? {
        switch outcome {
        case .failed(let counterexample):
            return counterexample

        case .expectedViolation(_, let counterexample):
            return counterexample

        case .passed, .suppressed:
            return nil
        }
    }
}
