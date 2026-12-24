/// How the cases counted by a result's `SpaceCoverage` were chosen.
///
/// The coverage of a walk and of a random sample are the same two numbers, and
/// the reports once took every result that had them for a walk. A sampled
/// failure then said "Deterministic walk" and gave no seed, so the run that
/// found it could not be repeated (issue #172).
enum CaseSelection: Sendable, Hashable {
    /// Every case was tried in order, with nothing random. It replays from the space.
    case walked

    /// The cases were drawn at random. They replay from the seed.
    case drawn

    /// The carriers were tried in order, and a suite drew at random for each.
    /// The position is the carrier's, and the inputs replay from the seed.
    case walkedCarriers
}

extension CheckResult {
    /// Whether this result comes from a walk with nothing random in it, so that
    /// a seed would replay nothing.
    var isDeterministicWalk: Bool { coverage != nil && caseSelection == .walked }
}
