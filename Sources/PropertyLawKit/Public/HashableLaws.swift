import PropertyBased

/// Run `Hashable` protocol laws over `Value` (PRD §4.3).
///
/// By default (`laws: .all`), the inherited `Equatable` suite runs first per
/// PRD §4.3 inheritance semantics. Pass `laws: .ownOnly` to skip Equatable.
///
/// Returned array order: Equatable laws (if `.all`) then Hashable laws —
/// `equalityConsistency` (Strict), `stabilityWithinProcess` (Conventional),
/// `distribution` (Heuristic).
///
/// **Coverage hints (M5).** Optional `coverage:` classifier populates
/// `CheckResult.coverageHints` on `Hashable.stabilityWithinProcess` and
/// `Hashable.distribution` (the unary-input laws). The pair-input
/// `equalityConsistency` law silently ignores the classifier. When `.all`
/// is set, the inherited Equatable suite also receives the classifier.
@discardableResult
public func checkHashablePropertyLaws<Value: Hashable & Sendable, Shrinker: SendableSequenceType>(
    for type: Value.Type = Value.self,
    using generator: Generator<Value, Shrinker>,
    options: LawCheckOptions = LawCheckOptions(),
    laws: LawSelection = .all,
    coverage: AnyCoverageClassifier<Value>? = nil
) async throws -> [CheckResult] {
    try await runPropertyLawSuite(options: options) {
        var results: [CheckResult] = []
        if laws == .all {
            results.append(contentsOf: try await collectingInheritedLaws(rebasing: options) {
                try await checkEquatablePropertyLaws(
                    for: type,
                    using: generator,
                    options: $0,
                    coverage: coverage
                )
            })
        }
        results.append(contentsOf: [
            await checkEqualityConsistency(source: .sampling(generator), options: options),
            await checkStabilityWithinProcess(source: .sampling(generator), options: options, coverage: coverage),
            await checkDistribution(generator: generator, options: options, coverage: coverage),
        ])
        return results
    }
}

/// The Hashable laws over **every case** of a bounded carrier.
///
/// `Hashable.equalityConsistency` is conditional on `x == y`, and that
/// antecedent is rare under a realistic generator: measured on a 100-value
/// domain it fired 4 times in 1 000 trials, and the inherited
/// `Equatable.transitivity` chain fired not at all. Walking a carrier makes
/// every pair and triple of it present by construction.
///
/// **`Hashable.distribution` is deliberately not run here, and that is the one
/// place a walked suite checks less than its sampled twin.** It judges how the
/// hashes of a whole sample spread out; over a walk the same question has an
/// exact answer that this entry does not compute.
/// `walkedHashableOmitsOnlyTheDistributionLaw` pins the difference so it stays
/// a decision rather than a drift.
@discardableResult
public func checkHashablePropertyLaws<Value: Hashable & Sendable>(
    for _: Value.Type = Value.self,
    overEvery carrier: Enumeration<Value>,
    options: LawCheckOptions = LawCheckOptions(),
    laws: LawSelection = .all
) async throws -> [CheckResult] {
    try await runPropertyLawSuite(options: options) {
        var results: [CheckResult] = []
        if laws == .all {
            results.append(contentsOf: try await collectingInheritedLaws(rebasing: options) {
                try await checkEquatablePropertyLaws(from: .enumerated(carrier), options: $0)
            })
        }
        results.append(contentsOf: [
            await checkEqualityConsistency(source: .enumerated(carrier), options: options),
            await checkStabilityWithinProcess(source: .enumerated(carrier), options: options, coverage: nil),
        ])
        return results
    }
}

private func checkEqualityConsistency<Value: Hashable & Sendable>(
    source: InputSource<Value>,
    options: LawCheckOptions
) async -> CheckResult {
    let applications = Applications()
    return await reportingApplications(applications, of: await runEqualValueBinaryLaw(
        "Hashable.equalityConsistency",
        source: source,
        options: options,
        property: { first, second in
            guard first == second else { return true }
            applications.record()
            return first.hashValue == second.hashValue
        },
        formatCounterexample: { first, second, _ in
            "x = \(first), y = \(second); x == y but hashValues differ "
                + "(\(first.hashValue) vs \(second.hashValue))"
        }
    ))
}

private func checkStabilityWithinProcess<Value: Hashable & Sendable>(
    source: InputSource<Value>,
    options: LawCheckOptions,
    coverage: AnyCoverageClassifier<Value>?
) async -> CheckResult {
    let classify: (@Sendable (Value) -> (classes: Set<String>, boundaries: Set<String>))?
    if let coverage {
        classify = { coverage.classify($0) }
    } else {
        classify = nil
    }
    return await runUnaryLaw(
        "Hashable.stabilityWithinProcess",
        source: source,
        options: options,
        // swiftlint:disable:next identical_operands - reflexivity is the law: the same value on both sides is the point
        property: { sample in sample.hashValue == sample.hashValue },
        formatCounterexample: { sample, _ in
            "x = \(sample); hashValue returned \(sample.hashValue) "
                + "then \(sample.hashValue) within the same process"
        },
        tier: .conventional,
        observation: PerLawDriver.Observation(classify: classify)
    )
}

/// Fails when the different values drawn give fewer than a tenth as many hashes.
/// The tenth has no statistical meaning; the law is Heuristic.
///
/// The hashes are compared with the number of different *values*, not with the
/// number of trials: three cases can't give more than three hashes, however
/// often they are drawn (issue #179).
///
/// This judges a whole budget at once, which `PropertyBackend` deliberately
/// doesn't model, so the loop is the kit's own.
private func checkDistribution<Value: Hashable & Sendable, Shrinker: SendableSequenceType>(
    generator: Generator<Value, Shrinker>,
    options: LawCheckOptions,
    coverage: AnyCoverageClassifier<Value>?
) async -> CheckResult {
    let accumulator: CoverageAccumulator? = coverage == nil ? nil : CoverageAccumulator()
    return await AggregateDriver.run(
        protocolLaw: "Hashable.distribution",
        tier: .heuristic,
        options: options,
        observation: AggregateDriver.Observation(coverageAccumulator: accumulator)
    ) { rng, count in
        var spread = HashSpread<Value>(draws: count)
        var lastSample: Value?
        for _ in 0..<count {
            let sample = generator.run(using: &rng)
            lastSample = sample
            spread.record(sample)
            if let coverage, let accumulator {
                let buckets = coverage.classify(sample)
                accumulator.record(classes: buckets.classes, boundaries: buckets.boundaries)
            }
        }
        guard let crowding = spread.crowding() else { return .passed }
        let sampleStr = lastSample.map { "\($0)" } ?? "<no samples>"
        return .failed(
            counterexample: "\(count) samples produced only \(crowding.hashes) unique hashValues, and at least "
                + "\(crowding.sharingOne) different values share one; last sample: \(sampleStr)"
        )
    }
}
