/// Turn a vacuous pass into a reported failure, saying accurately *why* the law
/// never applied.
///
/// Conventional tier: neither cause is the law's fault, so this reports rather
/// than throws — `.strict` promotes it.
///
/// **This is a floor, not a defence.** It reports a law that never applied. It
/// says nothing about a law that applied only to cases which could not have
/// refuted it — measured on a non-transitive `==` over a 100-value domain, the
/// antecedent fired twice per thousand trials and the refuting configuration
/// zero times, so a counter would have reported the law as working. No counter
/// can close that gap: telling a *telling* application from a harmless one needs
/// the answer you were looking for. Walking the carrier does close it, by
/// applying the law to every case rather than hoping the sample was telling.
///
/// **The two causes of never-applying are not the same finding, and only a run
/// that tried every case can tell them apart.** Sampled, a zero-application run means "the draws never produced
/// a qualifying case", which might be a narrow generator or might be a case that
/// cannot exist — the count is zero either way and the harness cannot see which.
/// Over a walk that covered its whole space the second reading is the only one
/// left, so the report stops being advice about the generator and becomes a fact
/// about the carrier. A *truncated* walk is back in the ambiguous case and is
/// treated as sampled, because the cases it did not reach are exactly the ones
/// that would have decided the question. Draws from a space that happened to
/// reach every case settle it as a walk does, and the report says that they were
/// draws.
///
/// The law's driver looked at the suppressions while the law still passed, so
/// they are looked at again for the failure made here (issue #174).
func requiringApplicableCases(
    _ result: CheckResult,
    _ applications: Applications,
    needing description: String,
    options: LawCheckOptions
) -> CheckResult {
    guard case .passed = result.outcome, applications.recorded == 0 else {
        return result.reporting(applications: applications.recorded)
    }
    var vacuous = result.reporting(applications: 0)
    vacuous.tier = .conventional
    vacuous.neverApplied = true
    vacuous.outcome = .failed(counterexample: vacuousCounterexample(for: result, needing: description))
    return LawSuppressionPolicy.rewriteIfIntentional(vacuous, in: options.suppressions)
}

private func vacuousCounterexample(for result: CheckResult, needing description: String) -> String {
    guard let coverage = result.coverage, coverage.isComplete else {
        return """
            vacuous: across \(result.trials) trials the generator never produced \
            \(description), so this law was never applied and its pass means nothing. \
            Widen the generator, or narrow the domain so the case is reachable.
            """
    }
    guard result.isDeterministicWalk else {
        return """
            vacuous: none of the \(coverage.spaceSize) cases contains \(description), so this \
            law was never applied and its pass means nothing. The \(result.trials) draws reached all \
            of them, so this is a property of the carrier rather than of sampling — widen the \
            carrier; no budget will help.
            """
    }
    return """
        vacuous: none of the \(result.trials) cases walked contains \(description), so this \
        law was never applied and its pass means nothing. The walk was complete, so this is a \
        property of the carrier rather than of sampling — widen the carrier; no budget will help.
        """
}

/// Attach a conditional law's application count without touching its verdict.
///
/// The counterpart to `requiringApplicableCases` for laws where a vacuous pass
/// is reported rather than enforced. Which of the two a law uses is a judgement
/// about blast radius, not about correctness: turning the count into a failure
/// on `Equatable.transitivity` was measured to redden 67 of the kit's own
/// 1 091 tests, every report of them true, and a diagnostic that large is one
/// people suppress rather than act on.
func reportingApplications(_ applications: Applications, of result: CheckResult) -> CheckResult {
    result.reporting(applications: applications.recorded)
}
