import PropertyBased

/// v3.3.0 — runtime harness for the `ValueSemantic` protocol. Samples a
/// script of mutations, applies it to a *copy* of a probe, and asserts the
/// original is untouched — the book's copy-mutate-compare property
/// (Chapter 9 §9.1.2).
///
/// **Two Strict-tier laws per call:**
///   - `copyMutationDoesNotLeak` (v3.3.0) — single-step: mutate a copy, the
///     original must be untouched (Examples 1–2: reference container / broken CoW).
///   - `copyMutationDoesNotLeakUnderInterleaving` (v3.5.0) — multi-step: mutate
///     a copy (interference), then mutate the original, which must still match an
///     interference-free replay (Example 3: a leak that only surfaces on the
///     original's *next* mutation, e.g. a stored closure capturing a heap `var`).
///
/// ## How a leak is observed
///
/// The harness constructs **two** independent, equal-valued probes via
/// `makeProbe()`: `original` (the instance under observation) and `reference`
/// (its twin). It copies `original` into `copy`, applies the sampled
/// mutation script to `copy` *alone*, then checks `original == reference`.
///
/// Each trial does this twice: with fresh probes, and with probes that have
/// both been given the same mutations first. A type that makes its storage on
/// the first mutation has nothing to share before that. When the same
/// mutations leave the two probes unequal, as when one stores a new `UUID`,
/// the trial checks the fresh probes only.
///
/// The interleaving law also changes the original and its twin after the copy
/// was made. When the two then differ, it makes the same changes to other
/// probes, without a copy. If those differ too, it tries again without the
/// changes at fault. So it doesn't find a leak that shows only in or after such
/// a change. State that every instance shares, such as a static counter, looks
/// the same and isn't found either.
///
/// Comparing against an independent twin — rather than a value-copied snapshot
/// of `original` — is deliberate: a leaky type shares reference-backed storage
/// across value copies, so a snapshot `let before = original` would share that
/// storage and mutate in lockstep, hiding the leak. Two probes built by
/// separate `makeProbe()` calls hold *separate* storage, so a mutation that
/// bleeds from `copy` into `original` moves `original` away from `reference`
/// and the law fails. A correct value type (or a correct
/// copy-on-write type whose `isKnownUniquelyReferenced` guard fires on every
/// mutating path) keeps `original == reference` and passes.
///
/// ## Shrinking (Chapter 9 §9.2.3)
///
/// On failure the driver shrinks the mutation scripts by dropping cases one at
/// a time, landing on the minimal "copy, then apply *these* mutation(s)"
/// reproduction — the book's target for making a value-semantics failure
/// actionable. Mutations before the copy are named only if the leak needs them.
///
/// - Parameter length: How many mutations a script has. No instance gets more
///   than the upper bound, before and after the copy together. With an upper
///   bound below 2, only fresh probes are copied. A check that fails, or whose
///   mutations can't be repeated, runs its scripts many times over. With
///   hundreds of mutations, or large probes, it can take minutes.
@discardableResult
public func checkValueSemanticPropertyLaws<Value: ValueSemantic & Sendable>(
    for type: Value.Type = Value.self,
    length: ClosedRange<Int> = ActionSequenceFactory.defaultLength,
    options: LawCheckOptions = LawCheckOptions()
) async throws -> [CheckResult]
where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
    try await runPropertyLawSuite(options: options) {
        [
            await checkCopyMutationDoesNotLeak(
                for: type,
                length: length,
                options: options
            ),
            await checkCopyMutationDoesNotLeakUnderInterleaving(
                for: type,
                length: length,
                options: options
            ),
        ]
    }
}

// MARK: - Per-law internals

/// v3.3.0 — the copy-mutate-compare check. Sample a mutation script, apply it
/// to a copy of a probe, and verify the original stays equal to an untouched
/// twin. A failure means a mutation to the copy was observable through the
/// original — shared mutable state leaking through a "value" type.
private func checkCopyMutationDoesNotLeak<Value: ValueSemantic & Sendable>(
    for _: Value.Type,
    length: ClosedRange<Int>,
    options: LawCheckOptions
) async -> CheckResult
where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
    let scriptGen = ActionSequenceFactory.actionSequence(
        forCaseIterable: Value.Mutation.self,
        length: length
    )
    return await PerLawDriver.run(
        protocolLaw: "ValueSemantic.copyMutationDoesNotLeak",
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
                trial.allSatisfy { run in originalIsUnchanged(of: Value.self, in: run) }
            },
            formatCounterexample: { trial, _ in
                let failing = trial.first { run in !originalIsUnchanged(of: Value.self, in: run) }
                return formatValueSemanticLeak(of: Value.self, trial: trial, failing: failing)
            },
            shrink: { trial in CopyRun.smaller(than: trial) }
        )
    )
}

/// v3.5.0 — the multi-step (interleaving) check. Some leaks are invisible to
/// the single-step law because the *copy's* mutation contaminates shared state
/// that only surfaces on the ORIGINAL's next mutation (pbt-book Ch. 9 §9.1.3 /
/// Example 3: a stored closure capturing a heap `var`). This law samples two
/// scripts — an interference script applied to a copy (`toCopy`), then one
/// applied to BOTH the subject and an independent, interference-free control
/// (`toOriginal`) — and asserts the subject still equals the control. A
/// value-safe type keeps them equal; a type whose copy leaks shared state into
/// the subject diverges. So does a value-safe type whose change can't be
/// repeated, such as one that stores a new `UUID`, and `interleavedLeak` tells
/// the two apart.
private func checkCopyMutationDoesNotLeakUnderInterleaving<Value: ValueSemantic & Sendable>(
    for _: Value.Type,
    length: ClosedRange<Int>,
    options: LawCheckOptions
) async -> CheckResult
where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
    let scriptGen = ActionSequenceFactory.actionSequence(
        forCaseIterable: Value.Mutation.self,
        length: length
    )
    return await PerLawDriver.run(
        protocolLaw: "ValueSemantic.copyMutationDoesNotLeakUnderInterleaving",
        tier: .strict,
        options: options,
        check: LawCheck(
            sample: { rng in
                let toCopy = scriptGen.run(using: &rng)
                let toOriginal = scriptGen.run(using: &rng)
                let beforeCopy = scriptGen.run(using: &rng)
                return CopyRun.trial(
                    beforeCopy: beforeCopy,
                    toCopy: toCopy,
                    toOriginal: toOriginal,
                    longest: length.upperBound,
                    using: &rng
                )
            },
            property: { trial in
                interleavedLeak(of: Value.self, in: trial) == nil
            },
            formatCounterexample: { trial, _ in
                let failing = interleavedLeak(of: Value.self, in: trial)
                return formatInterleavedLeak(of: Value.self, trial: trial, failing: failing)
            },
            shrink: { trial in CopyRun.smaller(than: trial) }
        )
    )
}

/// One run of the single-step law: the original still equals its twin after the
/// copy was changed.
private func originalIsUnchanged<Value: ValueSemantic>(
    of _: Value.Type,
    in run: CopyRun<Value.Mutation>
) -> Bool {
    guard let (original, reference) = twins(
        after: run.beforeCopy,
        makeProbe: Value.makeProbe,
        apply: Value.apply
    ) else { return true }
    var copy = original
    for mutation in run.toCopy {
        Value.apply(mutation, to: &copy)
    }
    return original == reference
}

/// The first leak in a trial of the interleaving law, or nil.
///
/// Each run is asked once. `trial.lazy.compactMap { … }.first` asks twice, and
/// stops the process when a leak doesn't show the second time.
private func interleavedLeak<Value: ValueSemantic>(
    of _: Value.Type,
    in trial: [CopyRun<Value.Mutation>]
) -> CopyRun<Value.Mutation>? {
    for run in trial {
        if let leak = interleavedLeak(of: Value.self, in: run) { return leak }
    }
    return nil
}

/// One run of the interleaving law: nil when it finds no leak, or else the run
/// that shows one.
///
/// A subject that differs from the control proves nothing when the changes made
/// to both can't be repeated. The run is then tried again without the changes
/// that can't, so that a leak beside one of them can still be found.
private func interleavedLeak<Value: ValueSemantic>(
    of _: Value.Type,
    in run: CopyRun<Value.Mutation>
) -> CopyRun<Value.Mutation>? {
    if originalMatchesReplay(of: Value.self, in: run) { return nil }
    if differenceComesFromTheCopy(of: Value.self, in: run) { return run }
    let rest = withoutUnrepeatableChanges(run, makeProbe: Value.makeProbe, apply: Value.apply)
    if originalMatchesReplay(of: Value.self, in: rest) { return nil }
    return differenceComesFromTheCopy(of: Value.self, in: rest) ? rest : nil
}

/// Whether the changes of a run that failed can be repeated, so that only the
/// copy can have made the difference.
///
/// When the run doesn't fail every time, either the copy leaks now and then or
/// a change gives another result now and then. It takes many more replays to
/// tell which.
private func differenceComesFromTheCopy<Value: ValueSemantic>(
    of _: Value.Type,
    in run: CopyRun<Value.Mutation>
) -> Bool {
    if run.toOriginal.isEmpty { return true }
    guard canBeRepeated(run, replays: 128, makeProbe: Value.makeProbe, apply: Value.apply) else { return false }
    let failsEveryTime = (0..<8).allSatisfy { _ in !originalMatchesReplay(of: Value.self, in: run) }
    return failsEveryTime || canBeRepeated(run, replays: 4_096, makeProbe: Value.makeProbe, apply: Value.apply)
}

/// The subject still equals the control after the copy was changed and both
/// were then given the same mutations.
private func originalMatchesReplay<Value: ValueSemantic>(
    of _: Value.Type,
    in run: CopyRun<Value.Mutation>
) -> Bool {
    guard var (subject, control) = twins(
        after: run.beforeCopy,
        makeProbe: Value.makeProbe,
        apply: Value.apply
    ) else { return true }
    var copy = subject
    for mutation in run.toCopy {
        Value.apply(mutation, to: &copy)
    }
    for mutation in run.toOriginal {
        Value.apply(mutation, to: &subject)
        Value.apply(mutation, to: &control)
    }
    return subject == control
}

// MARK: - Counterexample formatting

/// v3.3.0 — describe the leaking script. When the two probes weren't equal to
/// begin with — a non-deterministic `makeProbe()` — it says that instead.
/// `failing` is nil when the trial passed on being repeated.
private func formatValueSemanticLeak<Value: ValueSemantic>(
    of _: Value.Type,
    trial: [CopyRun<Value.Mutation>],
    failing: CopyRun<Value.Mutation>?
) -> String {
    if let message = unequalProbes(of: Value.self, makeProbe: Value.makeProbe) { return message }
    guard let run = failing, !run.toCopy.isEmpty else {
        return failureThatDoesNotRepeat(of: Value.self, trial: trial)
    }
    let copied = run.beforeCopy.isEmpty
        ? "copying a probe"
        : "applying \(listed(run.beforeCopy)) to a probe, copying it"
    return "\(Value.self) leaks shared mutable state: after \(copied) and "
        + "applying \(listed(run.toCopy)) to the copy alone, the original changed "
        + "(original != an untouched twin). Minimal reproduction: "
        + (run.beforeCopy.isEmpty ? "copy" : "apply \(listed(run.beforeCopy)), copy")
        + ", then apply the \(run.toCopy.count) listed mutation(s) to the copy."
}

/// v3.5.0 — describe an interleaving leak: the mutations made to the copy
/// contaminated shared state that surfaced when the subject then ran its own
/// script, diverging it from an interference-free control. Unequal probes are
/// reported as in `formatValueSemanticLeak`.
private func formatInterleavedLeak<Value: ValueSemantic>(
    of _: Value.Type,
    trial: [CopyRun<Value.Mutation>],
    failing: CopyRun<Value.Mutation>?
) -> String {
    if let message = unequalProbes(of: Value.self, makeProbe: Value.makeProbe) { return message }
    guard let run = failing, !run.toCopy.isEmpty || !run.toOriginal.isEmpty else {
        return failureThatDoesNotRepeat(of: Value.self, trial: trial)
    }
    let first = run.beforeCopy.isEmpty ? "" : "applying \(listed(run.beforeCopy)) to a probe first, then "
    return "\(Value.self) leaks shared mutable state across a copy: \(first)applying "
        + "\(listed(run.toCopy)) to a copy, then \(listed(run.toOriginal)) to the original, "
        + "diverged the original from an interference-free replay of "
        + "\(listed(run.beforeCopy + run.toOriginal)) "
        + "— the copy's mutations contaminated state the original later observed."
}
