import PropertyBased

/// v3.7.0 — runtime harness for the `DefensiveCopy` protocol (pbt-book Ch. 9
/// §9.3). Three Strict-tier laws:
///
///   - `copyIsDistinctInstance` — `x.copyUnderTest() !== x`. A defensive copy
///     must be a *new object*; a `copy()` that returns `self` is the classic bug.
///   - `copyIsIndependent` — mutating `x.copyUnderTest()` must not affect `x`.
///     The `ValueSemantic` copy-mutate-compare law with the copy operation being
///     `copyUnderTest()`; catches a shallow copy sharing a mutable reference.
///   - `copyEqualsSource` — `x.copyUnderTest() == x`. Catches a copy that
///     loses part of the value, or all of it.
///
/// Leak observation mirrors `ValueSemantic`: two independent, equal-valued
/// probes (`original`, `reference`), and a comparison against the twin — never
/// a snapshot of `original`, which would share the leaked storage. As there,
/// each trial copies a fresh probe and one that was changed first, and
/// `copyIsIndependent` checks only the fresh one when those changes leave the
/// two probes unequal.
///
/// - Parameter length: How many mutations a script has. No instance gets more
///   than the upper bound, before and after the copy together. With an upper
///   bound below 2, `copyIsIndependent` copies only fresh probes.
@discardableResult
public func checkDefensiveCopyPropertyLaws<Value: DefensiveCopy & Sendable>(
    for type: Value.Type = Value.self,
    length: ClosedRange<Int> = ActionSequenceFactory.defaultLength,
    options: LawCheckOptions = LawCheckOptions()
) async throws -> [CheckResult]
where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
    try await runPropertyLawSuite(options: options) {
        [
            await checkCopyIsDistinctInstance(for: type, length: length, options: options),
            await checkCopyIsIndependent(for: type, length: length, options: options),
            await checkCopyEqualsSource(for: type, length: length, options: options),
        ]
    }
}

// MARK: - Per-law internals

/// `x.copyUnderTest() !== x` — after driving `x` to an arbitrary reachable state,
/// its copy must be a distinct object. `false` ⇒ the copy method returned `self`.
private func checkCopyIsDistinctInstance<Value: DefensiveCopy & Sendable>(
    for _: Value.Type,
    length: ClosedRange<Int>,
    options: LawCheckOptions
) async -> CheckResult
where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
    let scriptGen = ActionSequenceFactory.actionSequence(forCaseIterable: Value.Mutation.self, length: length)
    return await PerLawDriver.run(
        protocolLaw: "DefensiveCopy.copyIsDistinctInstance",
        tier: .strict,
        options: options,
        check: LawCheck(
            sample: { rng in scriptGen.run(using: &rng) },
            property: { script in
                let subject = Value.makeProbe()
                for mutation in script {
                    Value.apply(mutation, to: subject)
                }
                return subject.copyUnderTest() !== subject
            },
            formatCounterexample: { _, _ in
                "\(Value.self).copyUnderTest() returned the SAME instance (=== the "
                    + "source), not a distinct object — a defensive copy must return "
                    + "a new object (the `return self` bug)."
            }
        )
    )
}

/// Mutating `x.copyUnderTest()` must not affect `x`. The `ValueSemantic`
/// independent-twin check with copy via `copyUnderTest()`; `false` ⇒ the copy
/// shares mutable reference state with the source (a shallow copy).
private func checkCopyIsIndependent<Value: DefensiveCopy & Sendable>(
    for _: Value.Type,
    length: ClosedRange<Int>,
    options: LawCheckOptions
) async -> CheckResult
where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
    let scriptGen = ActionSequenceFactory.actionSequence(forCaseIterable: Value.Mutation.self, length: length)
    return await PerLawDriver.run(
        protocolLaw: "DefensiveCopy.copyIsIndependent",
        tier: .strict,
        options: options,
        check: LawCheck(
            sample: { rng in
                let toCopy = scriptGen.run(using: &rng)
                let beforeCopy = scriptGen.run(using: &rng)
                return CopyRun.trial(
                    beforeCopy: beforeCopy,
                    toCopy: toCopy,
                    toOriginal: [],
                    longest: length.upperBound,
                    using: &rng
                )
            },
            property: { trial in
                trial.allSatisfy { run in sourceIsUnchanged(of: Value.self, in: run) }
            },
            formatCounterexample: { trial, _ in
                let failing = trial.first { run in !sourceIsUnchanged(of: Value.self, in: run) }
                return formatDependentCopy(of: Value.self, trial: trial, failing: failing)
            },
            shrink: { trial in CopyRun.smaller(than: trial) }
        )
    )
}

/// One run of `copyIsIndependent`: the source still equals its twin after the
/// copy was changed.
private func sourceIsUnchanged<Value: DefensiveCopy>(
    of _: Value.Type,
    in run: CopyRun<Value.Mutation>
) -> Bool {
    guard let (original, reference) = twins(
        after: run.beforeCopy,
        makeProbe: Value.makeProbe,
        apply: { mutation, probe in Value.apply(mutation, to: probe) }
    ) else { return true }
    let copy = original.copyUnderTest()
    for mutation in run.toCopy {
        Value.apply(mutation, to: copy)
    }
    return original == reference
}

/// Whether making the copy is enough to change the source, with nothing applied to the copy. It tries several times,
/// because some copy methods do so only now and then.
private func copyingChangesTheSource<Value: DefensiveCopy>(
    of _: Value.Type,
    after start: [Value.Mutation]
) -> Bool {
    (0..<8).contains { _ in
        let source = changedProbe(of: Value.self, by: start)
        let untouched = changedProbe(of: Value.self, by: start)
        guard source == untouched else { return false }
        _ = source.copyUnderTest()
        return source != untouched
    }
}

/// `failing` is nil when the trial passed on being repeated.
private func formatDependentCopy<Value: DefensiveCopy>(
    of _: Value.Type,
    trial: [CopyRun<Value.Mutation>],
    failing: CopyRun<Value.Mutation>?
) -> String {
    let run = failing ?? trial[0]
    // After changes the twins were seen to be equal, so a run that then only copies blames the copy method for certain.
    let onlyCopied = run.toCopy.isEmpty && !run.beforeCopy.isEmpty
    if !onlyCopied, let message = unequalProbes(of: Value.self, makeProbe: Value.makeProbe) { return message }
    let before = listed(run.beforeCopy)
    if onlyCopied || copyingChangesTheSource(of: Value.self, after: run.beforeCopy) {
        let copied = run.beforeCopy.isEmpty ? "copying a fresh probe" : "applying \(before) to a probe and copying it"
        return "\(Value.self).copyUnderTest() changes its source: after \(copied), the source changed "
            + "(source != an untouched twin). Nothing was applied to the copy."
    }
    guard failing != nil, !run.toCopy.isEmpty else {
        return failureThatDoesNotRepeat(of: Value.self, trial: trial)
    }
    let copied = run.beforeCopy.isEmpty ? "copying" : "applying \(before) to a probe, copying it"
    return "\(Value.self) makes a shallow copy: after \(copied) and applying "
        + "\(listed(run.toCopy)) to the copy alone, the source changed (source != an "
        + "untouched twin) — copyUnderTest() shares mutable reference state "
        + "with the source. Minimal reproduction: "
        + (run.beforeCopy.isEmpty ? "copy" : "apply \(before), copy")
        + ", then apply the \(run.toCopy.count) listed mutation(s) to the copy."
}

/// `x.copyUnderTest() == x`, for a fresh `x` and for one driven to an arbitrary
/// reachable state. `false` ⇒ the copy lost or changed part of the value.
private func checkCopyEqualsSource<Value: DefensiveCopy & Sendable>(
    for _: Value.Type,
    length: ClosedRange<Int>,
    options: LawCheckOptions
) async -> CheckResult
where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
    let scriptGen = ActionSequenceFactory.actionSequence(forCaseIterable: Value.Mutation.self, length: length)
    return await PerLawDriver.run(
        protocolLaw: "DefensiveCopy.copyEqualsSource",
        tier: .strict,
        options: options,
        check: LawCheck(
            sample: { rng in
                let beforeCopy = scriptGen.run(using: &rng)
                return beforeCopy.isEmpty ? [CopyRun()] : [CopyRun(), CopyRun(beforeCopy: beforeCopy)]
            },
            property: { trial in
                trial.allSatisfy { run in copyIsEqual(of: Value.self, in: run) }
            },
            formatCounterexample: { trial, _ in
                guard let failing = trial.first(where: { run in !copyIsEqual(of: Value.self, in: run) }) else {
                    return formatPassingUnequalCopy(of: Value.self, trial: trial)
                }
                return formatUnequalCopy(of: Value.self, run: failing)
            },
            shrink: { trial in CopyRun.smaller(than: trial) }
        )
    )
}

/// One run of `copyEqualsSource`.
///
/// A faithful copy can still be unequal to its source: an array that holds a NaN
/// isn't equal to another one with the same elements. Two copies then differ from
/// each other too. So do two that each get a new ID, which is a fault, and only a
/// source that holds something like a NaN is let off.
private func copyIsEqual<Value: DefensiveCopy>(
    of _: Value.Type,
    in run: CopyRun<Value.Mutation>
) -> Bool {
    let source = changedProbe(of: Value.self, by: run.beforeCopy)
    let copy = source.copyUnderTest()
    if copy == source { return true }
    return copy != source.copyUnderTest() && FieldComparison.holdsAPartUnequalToItself(source)
}

private func changedProbe<Value: DefensiveCopy>(of _: Value.Type, by mutations: [Value.Mutation]) -> Value {
    let probe = Value.makeProbe()
    for mutation in mutations {
        Value.apply(mutation, to: probe)
    }
    return probe
}

private func formatUnequalCopy<Value: DefensiveCopy>(
    of _: Value.Type,
    run: CopyRun<Value.Mutation>
) -> String {
    let changes = listed(run.beforeCopy)
    // The copy has what a second probe with the same changes has, so it is the source that lost it.
    if changedProbe(of: Value.self, by: run.beforeCopy).copyUnderTest()
        == changedProbe(of: Value.self, by: run.beforeCopy) {
        let copied = run.beforeCopy.isEmpty ? "copying a fresh probe" : "applying \(changes) to a probe and copying it"
        return "\(Value.self).copyUnderTest() changes its source: after \(copied), the copy isn't equal "
            + "to the source (copy != source) but is equal to an untouched twin."
    }
    let unequal = run.beforeCopy.isEmpty
        ? "the copy of a fresh probe isn't equal to it"
        : "after applying \(changes) to a probe, its copy isn't equal to it"
    return "\(Value.self).copyUnderTest() doesn't keep the value: \(unequal) "
        + "(copy != source). The copy must hold everything that `==` compares."
}

/// For a trial that failed and passes when it is repeated. Which run failed isn't known.
private func formatPassingUnequalCopy<Value: DefensiveCopy>(
    of _: Value.Type,
    trial: [CopyRun<Value.Mutation>]
) -> String {
    "\(Value.self).copyUnderTest() doesn't always keep the value: a copy wasn't equal to its source, "
        + "but was when the trial was repeated. Changes made before the copy: "
        + trial.map { run in listed(run.beforeCopy) }.joined(separator: " or ") + "."
}
