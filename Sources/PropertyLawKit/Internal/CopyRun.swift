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

/// A list of changes as a counterexample shows it, such as `[open, write]`.
func listed<Mutation>(_ mutations: [Mutation]) -> String {
    "[" + mutations.map { "\($0)" }.joined(separator: ", ") + "]"
}
