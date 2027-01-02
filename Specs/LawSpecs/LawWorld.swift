/// What one scenario has set up. Each scenario gets its own, and nothing in it is shared, so scenarios can run in
/// parallel. A scenario is about one part of the package, so it uses only some of these.
final class LawWorld {
    /// A package on disk, for the steps that run the discovery tool or a macro.
    let discovery = DiscoveryWorld()

    /// A compiled type and what a law check did with it.
    let kit = KitWorld()

    /// For the async laws.
    let asyncLaws = AsyncWorld()

    /// For `withJobOrders`.
    let ownTests = OwnTestWorld()

    // What only one group of features needs.
    let checks = CheckWorld()
    let advisory = AdvisoryWorld()
    let verdicts = VerdictWorld()
    let inputs = InputWorld()
    let library = LibraryLawWorld()
    let kitDefined = KitDefinedWorld()
}
