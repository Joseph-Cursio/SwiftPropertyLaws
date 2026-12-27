/// The changes made around one copy, in a trial of a copy law (`ValueSemantic`, `DefensiveCopy`).
///
/// A leak may show only when the copied value is fresh, or only once it has been changed: a type that makes its storage
/// on the first change has nothing to share before that. So a trial is two runs, one of each (`trial`).
struct CopyRun<Mutation: Sendable>: Sendable {
    /// Made to the original and to its twin, before the copy is made.
    var beforeCopy: [Mutation] = []

    /// Made to the copy alone.
    var toCopy: [Mutation] = []

    /// Made to the original and to its twin, after the copy has been changed.
    var toOriginal: [Mutation] = []

    /// A run on a fresh value, and one on a value that `beforeCopy` changes first.
    ///
    /// No value gets more than `longest` changes, before and after the copy together. A correct type may stop the
    /// process beyond that, as when a number overflows, and `longest` is how far its author said to go. So the second
    /// run takes only the start of each list, up to a cut drawn at random. There is none when `longest` is below 2.
    static func trial(
        beforeCopy: [Mutation],
        toCopy: [Mutation],
        toOriginal: [Mutation],
        longest: Int,
        using rng: inout some RandomNumberGenerator
    ) -> [Self] {
        let fresh = Self(toCopy: toCopy, toOriginal: toOriginal)
        guard longest > 1 else { return [fresh] }
        let cut = Int.random(in: 1..<longest, using: &rng)
        let changed = Self(
            beforeCopy: Array(beforeCopy.prefix(cut)),
            toCopy: Array(toCopy.prefix(longest - cut)),
            toOriginal: Array(toOriginal.prefix(longest - cut))
        )
        return changed.beforeCopy.isEmpty ? [fresh] : [fresh, changed]
    }

    /// Smaller trials to try when `trial` fails: each run by itself, then the run left with one change fewer.
    static func smaller(than trial: [Self]) -> [[Self]] {
        guard trial.count == 1, let run = trial.first else { return trial.map { [$0] } }
        let parts: [WritableKeyPath<Self, [Mutation]>] = [\.beforeCopy, \.toCopy, \.toOriginal]
        return parts.flatMap { part in
            run[keyPath: part].indices.map { index in
                var smaller = run
                smaller[keyPath: part].remove(at: index)
                return [smaller]
            }
        }
    }
}

/// Two probes that have both been given the changes of `start`, or nil when that leaves them unequal.
///
/// Then a change can't be repeated, as when it stores a new `UUID` or a NaN, and comparing the two says nothing about a
/// copy. Fresh probes always come back, so a law still fails when those aren't equal.
func twins<Value: Equatable, Mutation>(
    after start: [Mutation],
    makeProbe: () -> Value,
    apply: (Mutation, inout Value) -> Void
) -> (Value, Value)? {
    var original = makeProbe()
    var reference = makeProbe()
    for mutation in start {
        apply(mutation, &original)
        apply(mutation, &reference)
    }
    return start.isEmpty || original == reference ? (original, reference) : nil
}

/// Whether equal probes given the changes of `run`, with no copy made, come out equal every time. They don't when a
/// change stores a new `UUID`, a NaN or a random number.
///
/// Replays are made in batches, which start small because most such changes show at once. How a batch is made matters:
/// - Its probes are all alive together. A `Set` takes its order from its address, and freed storage is used again.
/// - Each change is made to all of them before the next. One after the other, they could all end on the same number of
///   a counter that starts again, where the original and its twin don't.
/// - None is copied. A copy-on-write type may be wrong only once it has been copied, and that is a leak.
///
/// A probe that differs from the others says nothing about the changes, so with unequal probes a law still fails.
func canBeRepeated<Value: Equatable, Mutation>(
    _ run: CopyRun<Mutation>,
    replays: Int,
    makeProbe: () -> Value,
    apply: (Mutation, inout Value) -> Void
) -> Bool {
    let fresh = makeProbe()
    var first: Value?
    var left = replays
    var size = 2
    while left > 0 {
        var batch = (0..<min(size, left)).map { _ in makeProbe() }.filter { $0 == fresh }
        for mutation in run.beforeCopy + run.toOriginal {
            for index in batch.indices { apply(mutation, &batch[index]) }
        }
        let expected = first ?? batch.first
        guard batch.allSatisfy({ $0 == expected }) else { return false }
        first = expected
        left -= size
        size = min(size * 2, 128)
    }
    return true
}

/// `run` with only those changes of `toOriginal` that can be repeated, each tried after the ones kept before it.
///
/// A change kept by luck costs a leak: the caller sees that what is left can't be repeated, and reports nothing.
func withoutUnrepeatableChanges<Value: Equatable, Mutation>(
    _ run: CopyRun<Mutation>,
    makeProbe: () -> Value,
    apply: (Mutation, inout Value) -> Void
) -> CopyRun<Mutation> {
    var kept = run
    kept.toOriginal = []
    for mutation in run.toOriginal {
        var longer = kept
        longer.toOriginal.append(mutation)
        if canBeRepeated(longer, replays: 16, makeProbe: makeProbe, apply: apply) { kept = longer }
    }
    return kept
}

/// What a copy law says when fresh probes aren't equal, or nil when they are. It compares several pairs, because some
/// types make an unequal probe only now and then.
///
/// The messages about shared state ask this first. Unequal probes can make those laws fail when nothing is shared, and
/// blaming shared state would send the reader after a leak that isn't there.
func unequalProbes<Value: Equatable>(of _: Value.Type, makeProbe: () -> Value) -> String? {
    let allEqual = (0..<8).allSatisfy { _ in
        let first = makeProbe()
        let second = makeProbe()
        return first == second
    }
    if allEqual { return nil }
    return "\(Value.self): two independently-built probes are not equal before any mutation — `makeProbe()` must "
        + "return an equal-valued, independently-constructed instance on every call."
}

/// For a trial that failed and then passed. What went wrong isn't known, so it names no cause.
func failureThatDoesNotRepeat<Value, Mutation>(of _: Value.Type, trial: [CopyRun<Mutation>]) -> String {
    let steps = trial.map { run in
        (run.beforeCopy.isEmpty ? "copy a probe" : "apply \(listed(run.beforeCopy)) to a probe, copy it")
            + (run.toCopy.isEmpty ? "" : ", apply \(listed(run.toCopy)) to the copy")
            + (run.toOriginal.isEmpty ? "" : ", apply \(listed(run.toOriginal)) to the original")
    }
    return "\(Value.self): a trial failed, but not every time it was repeated. Check that `makeProbe()` returns an "
        + "equal value on every call, then look for state that the copy shares, and at `apply`. The trial: "
        + steps.joined(separator: "; or ") + "."
}

/// A list of changes as a counterexample shows it, such as `[open, write]`.
func listed<Mutation>(_ mutations: [Mutation]) -> String {
    "[" + mutations.map { "\($0)" }.joined(separator: ", ") + "]"
}
