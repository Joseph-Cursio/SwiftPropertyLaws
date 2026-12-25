/// Runs an inherited protocol's `check…PropertyLaws` suite and returns all its
/// results, failed ones included, without reporting any: the check that inherits
/// the laws reports them once, with its own.
///
/// Every `check<Protocol>PropertyLaws` that chains its parent under `laws: .all`
/// goes through here. Call sites pass the single varying piece — the parent
/// invocation — as `check`, which receives the options to run it with.
///
/// The closure form also covers the two non-uniform cases: collection suites
/// that thread `sequenceOptions:` into the parent call (captured by the closure)
/// and `SignedInteger`'s two independent parent chains (two separate calls).
///
/// **An error is rethrown.** A catch-all here once returned `[]`, so a check that
/// threw tested nothing and looked like a pass.
func collectingInheritedLaws(
    rebasing options: LawCheckOptions,
    _ check: (LawCheckOptions) async throws -> [CheckResult]
) async throws -> [CheckResult] {
    // **Mutate a copy.** The rebuild this replaces named five of `LawCheckOptions`' fields (eight then),
    // so `expectedReplayEnvironment`, `replayRelaxation` and `allowNaN` were silently reset to
    // their defaults for every inherited law — a caller who set `allowNaN: true` had it quietly
    // ignored on the parent protocol's laws. The initialiser's parameters have defaults, so the
    // omission compiled and nothing went red.
    //
    // Only who reports the failures is meant to change here; that is what "rebasing" means.
    var inheritedOptions = options
    inheritedOptions.leavesReportingToCaller = true
    return try await check(inheritedOptions)
}
