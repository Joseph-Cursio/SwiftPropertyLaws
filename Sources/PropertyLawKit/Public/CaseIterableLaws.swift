import PropertyBased

/// Run `CaseIterable` protocol laws over `Value` (PRD §4.3).
///
/// One Strict-tier law:
///
/// - **Exactly-once enumeration**: `allCases` lists no case twice, and lists
///   every value that the generator gives. The compiler's own `allCases` does
///   both. The law is for one written by hand, which can forget a case that was
///   added later.
///
/// A case left out is only found if the generator gives it. A generator that
/// draws from `allCases` never does, so list the cases in it:
///
/// ```swift
/// Gen<Plan?>.element(of: [.free, .team, .business]).compactMap { $0 }
/// ```
///
/// A type that leaves a case out on purpose, such as `unknown`, breaks the law,
/// and so does one that lists only some values of a case with an associated
/// value. Keep the others out of the generator, or suppress the law.
///
/// An empty `allCases` is reported without running the generator. One that draws
/// from it would never return. An enum without cases is reported too, since the
/// check can't tell that its empty list is right.
///
/// `CaseIterable` is on the macro/plugin's `unemittable` list — types that
/// declare `: CaseIterable` don't get this check emitted automatically;
/// callers invoke it manually when they want it. The Conventional rationale
/// is that most `: CaseIterable` adoptions exist to expose `allCases` for
/// list iteration, not to test protocol-level correctness, and synthesized
/// conformances never violate this law.
@discardableResult
public func checkCaseIterablePropertyLaws<
    Value: CaseIterable & Hashable & Sendable,
    Shrinker: SendableSequenceType
>(
    for _: Value.Type = Value.self,
    using generator: Generator<Value, Shrinker>,
    options: LawCheckOptions = LawCheckOptions()
) async throws -> [CheckResult] {
    try await runPropertyLawSuite(options: options) {
        guard Value.allCases.isEmpty == false else {
            return [await reportNoCases(options: options)]
        }
        return [
            await runUnaryLaw(
                "CaseIterable.exactlyOnce",
                generator: generator,
                options: options,
                property: { sample in exactlyOnceCounterexample(for: sample) == nil },
                formatCounterexample: { sample, _ in
                    exactlyOnceCounterexample(for: sample) ?? "<no counterexample>"
                }
            ),
        ]
    }
}

private func reportNoCases(options: LawCheckOptions) async -> CheckResult {
    await PerLawDriver.run(
        protocolLaw: "CaseIterable.exactlyOnce",
        tier: .strict,
        options: options,
        check: LawCheck<Void>(
            sample: { _ in () },
            property: { _ in false },
            formatCounterexample: { _, _ in "T.allCases is empty" }
        )
    )
}

private func exactlyOnceCounterexample<Value: CaseIterable & Hashable>(for sample: Value) -> String? {
    let cases = Array(Value.allCases)
    let unique = Set(cases)
    var faults: [String] = []
    if unique.count != cases.count {
        let duplicates = Dictionary(grouping: cases) { $0 }
            .compactMapValues { $0.count > 1 ? $0.count : nil }
        faults.append(
            "T.allCases has \(cases.count) entries but only "
                + "\(unique.count) unique values; duplicates: \(duplicates)"
        )
    }
    if unique.contains(sample) == false {
        faults.append(
            "T.allCases has \(cases.count) entries and leaves out \(sample), which the generator gave"
        )
    }
    return faults.isEmpty ? nil : faults.joined(separator: "; ")
}
