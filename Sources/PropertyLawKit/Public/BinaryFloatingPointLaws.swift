import PropertyBased

/// Run `BinaryFloatingPoint` protocol laws over `Value` (PRD §4.3).
///
/// Default `laws: .all` runs the inherited `FloatingPoint` suite first
/// (which is itself own-only — see `FloatingPointLaws.swift` for the
/// rationale on not auto-running the algebraic chain). `.ownOnly` skips
/// FloatingPoint's nine always-on plus five `allowNaN`-gated laws.
///
/// Returned-array order: inherited FloatingPoint laws first (when `.all`),
/// then four BinaryFloatingPoint laws — `radix2Constraint`,
/// `significandExponentReconstruction`, `binadeMembership`,
/// `convertingFromIntegerExactness` (all Strict).
@discardableResult
public func checkBinaryFloatingPointPropertyLaws<
    Value: BinaryFloatingPoint & Sendable,
    Shrinker: SendableSequenceType
>(
    for type: Value.Type = Value.self,
    using generator: Generator<Value, Shrinker>,
    options: LawCheckOptions = LawCheckOptions(),
    laws: LawSelection = .all
) async throws -> [CheckResult] {
    try await runPropertyLawSuite(options: options) {
        var results: [CheckResult] = []
        if laws == .all {
            // `allowNaN` gates five of the inherited laws and arrives through the
            // collector's copy, like every other field — no rebuild here.
            results.append(contentsOf: try await collectingInheritedLaws(rebasing: options) {
                try await checkFloatingPointPropertyLaws(
                    for: type,
                    using: generator,
                    options: $0
                )
            })
        }
        results.append(contentsOf: [
            await checkRadix2Constraint(type: type, options: options),
            await checkSignificandExponentReconstruction(generator: generator, options: options),
            await checkBinadeMembership(generator: generator, options: options),
            await checkConvertingFromIntegerExactness(generator: generator, options: options),
        ])
        return results
    }
}

private func checkRadix2Constraint<Value: BinaryFloatingPoint & Sendable>(
    type _: Value.Type,
    options: LawCheckOptions
) async -> CheckResult {
    await PerLawDriver.run(
        protocolLaw: "BinaryFloatingPoint.radix2Constraint",
        tier: .strict,
        options: options,
        check: LawCheck(
            sample: { _ in 0 },
            property: { _ in Value.radix == 2 },
            formatCounterexample: { _, _ in
                "Value.radix = \(Value.radix), expected 2"
            }
        )
    )
}

private func checkSignificandExponentReconstruction<
    Value: BinaryFloatingPoint & Sendable,
    Shrinker: SendableSequenceType
>(
    generator: Generator<Value, Shrinker>,
    options: LawCheckOptions
) async -> CheckResult {
    await runUnaryLaw(
        "BinaryFloatingPoint.significandExponentReconstruction",
        generator: generator,
        options: options,
        property: { sample in
            guard sample.isFinite, !sample.isZero else { return true }
            let reconstructed = Value(
                sign: sample.sign,
                exponent: sample.exponent,
                significand: sample.significand
            )
            return reconstructed == sample
        },
        formatCounterexample: { sample, _ in
            let reconstructed = Value(
                sign: sample.sign,
                exponent: sample.exponent,
                significand: sample.significand
            )
            return "x = \(sample); Value(sign:, exponent:, significand:) = "
                + "\(reconstructed), expected x"
        }
    )
}

private func checkBinadeMembership<
    Value: BinaryFloatingPoint & Sendable,
    Shrinker: SendableSequenceType
>(
    generator: Generator<Value, Shrinker>,
    options: LawCheckOptions
) async -> CheckResult {
    await runUnaryLaw(
        "BinaryFloatingPoint.binadeMembership",
        generator: generator,
        options: options,
        property: { sample in
            guard sample.isFinite, !sample.isZero, !sample.isSubnormal else { return true }
            // `binade` carries the sign of the original value and is
            // the largest power of two ≤ |x| in magnitude. The next
            // binade up is `2 * |binade|` for normal floats. Both
            // bounds use magnitude so the law holds for negative
            // samples too.
            let absoluteBinade = sample.binade.magnitude
            let absoluteValue = sample.magnitude
            let nextBinade = absoluteBinade * 2
            return absoluteBinade <= absoluteValue && absoluteValue < nextBinade
        },
        formatCounterexample: { sample, _ in
            let absoluteBinade = sample.binade.magnitude
            return "x = \(sample); |binade| = \(absoluteBinade), |x| = \(sample.magnitude); "
                + "expected |binade| <= |x| < 2·|binade|"
        }
    )
}

private func checkConvertingFromIntegerExactness<
    Value: BinaryFloatingPoint & Sendable,
    Shrinker: SendableSequenceType
>(
    generator: Generator<Value, Shrinker>,
    options: LawCheckOptions
) async -> CheckResult {
    // The generator parameter is unused — this law samples small integers
    // from a fixed range to exercise the Self(exactly: Int) round-trip.
    _ = generator
    return await PerLawDriver.run(
        protocolLaw: "BinaryFloatingPoint.convertingFromIntegerExactness",
        tier: .strict,
        options: options,
        check: LawCheck(
            sample: { rng in Int.random(in: -1_024...1_024, using: &rng) },
            property: { source in
                guard let asValue = Value(exactly: source) else { return true }
                return !saysItIsAFraction(asValue) && Int(exactly: asValue) == source
            },
            formatCounterexample: { source, _ in
                guard let asValue = Value(exactly: source) else {
                    return "n = \(source); Value(exactly:) returned nil (skipped)"
                }
                let conversion = "n = \(source); Value(exactly:) = \(asValue); "
                if saysItIsAFraction(asValue) {
                    return conversion + "its isZero is false and its exponent is \(asValue.exponent). "
                        + "Only a fraction has both, so Int(exactly:) was not called"
                }
                return conversion + "Int(exactly:) = \(String(describing: Int(exactly: asValue)))"
            }
        )
    )
}

/// Whether `value` says that it lies between -1 and 1 and isn't zero, so that it is no integer.
///
/// `Int(exactly:)` must not be asked about such a value. A zero whose `isZero` is wrongly false is
/// one, and its exponent is `Int.min`. The standard library subtracts from that exponent, and the
/// overflow stops the process before any law is reported.
private func saysItIsAFraction<Value: BinaryFloatingPoint>(_ value: Value) -> Bool {
    !value.isZero && value.exponent < 0
}
