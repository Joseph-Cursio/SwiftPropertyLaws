import PropertyBased

/// Run `IteratorProtocol` protocol laws (PRD §4.3).
///
/// Parameterized over the host `Sequence` rather than the iterator itself: the
/// check makes a fresh iterator inside each trial via `makeIterator()`. This
/// keeps the API Sendable-clean (most iterators are reference-shaped and not
/// Sendable, but the sequence value is) and matches how iterators are used in
/// idiomatic Swift code.
///
/// Laws (both Conventional tier — see PRD §4.3 IteratorProtocol):
/// - **Termination stability**: once `next()` returns `nil`, subsequent calls
///   also return `nil` (the iterator stays exhausted). Once a sequence is still
///   going at the limit below, the law reads at most 10,000 elements of each
///   later one, or 100 times its `underestimatedCount`.
/// - **Single-pass yield**: the iterator ends. One that is still going after
///   `sequenceOptions.elementLimit` elements, or 100 times the sequence's
///   `underestimatedCount` when that is more, is reported as endless.
///
/// A sequence that is endless on purpose is reported too. Leave the law out
/// with `.skip(.iteratorProtocol(.singlePassYield), reason: …)`. Then termination
/// stability reads 10,000 elements from the start. Without the skip, an iterator
/// that overflows before the limit stops the test run.
///
/// No `Element: Equatable` constraint — both laws observe only nil/non-nil
/// termination behavior, never element values, so tuple-element carriers
/// (Dictionary-shaped Sequences) run them too (Phase 2 M3 of the
/// collections/async workplan).
@discardableResult
public func checkIteratorProtocolPropertyLaws<S: Sequence & Sendable, Sh: SendableSequenceType>(
    for _: S.Type = S.self,
    using generator: Generator<S, Sh>,
    options: LawCheckOptions = LawCheckOptions(),
    sequenceOptions: SequenceLawOptions = SequenceLawOptions()
) async throws -> [CheckResult]
where S.Element: Sendable {
    let elementLimit = sequenceOptions.elementLimit
    let mayBeEndless = LawSuppressionPolicy.match(
        protocolLaw: "IteratorProtocol.singlePassYield",
        kind: .skip,
        in: options.suppressions
    ) != nil
    let firstLimit = mayBeEndless ? StabilityLimit.lowered(elementLimit) : elementLimit
    let stabilityLimit = StabilityLimit(firstLimit)
    return try await runPropertyLawSuite(options: options) {
        [
            await runUnaryLaw(
                "IteratorProtocol.terminationStability",
                generator: generator,
                options: options,
                property: { sample in
                    iteratorTerminationCounterexample(
                        for: sample,
                        limit: stabilityLimit.current,
                        whenEndless: stabilityLimit.lower
                    ) == nil
                },
                formatCounterexample: { sample, _ in
                    iteratorTerminationCounterexample(for: sample, limit: firstLimit) ?? "<no counterexample>"
                },
                tier: .conventional
            ),
            await runUnaryLaw(
                "IteratorProtocol.singlePassYield",
                generator: generator,
                options: options,
                property: { sample in
                    iteratorSinglePassCounterexample(for: sample, limit: elementLimit) == nil
                },
                formatCounterexample: { sample, _ in
                    iteratorSinglePassCounterexample(for: sample, limit: elementLimit) ?? "<no counterexample>"
                },
                tier: .conventional
            ),
        ]
    }
}

/// Returns the counterexample string when termination stability is violated,
/// else `nil`. Property closure and formatter both call this — on failure
/// the iteration runs twice, which is fine (one trial path).
private func iteratorTerminationCounterexample<S: Sequence>(
    for sample: S,
    limit: Int,
    whenEndless: () -> Void = {}
) -> String? {
    var iterator = sample.makeIterator()
    guard ends(&iterator, within: readingLimit(for: sample, atLeast: limit)) else {
        // Couldn't observe termination — that's single-pass-yield's problem.
        whenEndless()
        return nil
    }
    let secondNil = iterator.next()
    let thirdNil = iterator.next()
    if secondNil != nil || thirdNil != nil {
        return "iterator over \(sample) returned nil then yielded another element on a "
            + "subsequent call (secondNil=\(String(describing: secondNil)), "
            + "thirdNil=\(String(describing: thirdNil)))"
    }
    return nil
}

private func iteratorSinglePassCounterexample<S: Sequence>(
    for sample: S,
    limit elementLimit: Int
) -> String? {
    let limit = readingLimit(for: sample, atLeast: elementLimit)
    var iterator = sample.makeIterator()
    if ends(&iterator, within: limit) { return nil }
    return "iterator over \(sample) was still going after \(limit) elements; suspected infinite "
        + "loop. If the sequence does end, raise "
        + "SequenceLawOptions.elementLimit. If it is endless on purpose, skip this law"
}

/// Reads the iterator to its end, or to one element more than `limit`.
private func ends<Iterator: IteratorProtocol>(_ iterator: inout Iterator, within limit: Int) -> Bool {
    var remaining = limit
    while iterator.next() != nil {
        if remaining <= 0 { return false }
        remaining -= 1
    }
    return true
}

/// `underestimatedCount` is a lower bound, so a sequence may give many more
/// elements than that.
private func readingLimit<S: Sequence>(for sample: S, atLeast limit: Int) -> Int {
    Swift.max(limit, sample.underestimatedCount &* 100)
}
