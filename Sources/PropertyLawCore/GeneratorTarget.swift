/// One generator that `GeneratorResolver` builds: the name a spelling
/// **found** — a shape's qualified name — never the spelling itself, because
/// one spelling names different types from different scopes: `Counted` is
/// `BitSet.Counted` inside `BitSet` and nothing at all outside it. The range is
/// part of it, because one type can have two generators: `Price` is bounded
/// inside a `Cart` that adds, and not inside an `Item` that doesn't. So is the
/// module, because two dependencies may each have a `Price`.
struct GeneratorTarget: Hashable {
    let name: String
    let integers: IntegerRange
    var module: String?

    /// The function that makes the type, if it leads back to itself.
    var helperName: String {
        RecursiveGeneratorEmitter.helperName(for: name, integers: integers)
    }
}
