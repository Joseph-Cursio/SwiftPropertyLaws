/// Types that lead back to each other, and the functions that make them.
///
/// `struct Person { let teams: [Team] }` and `struct Team { let members:
/// [Person] }` are one group, and so is a `Folder` that holds folders. Every
/// member gets a function, and the functions call each other. So a member has
/// the same generator whichever of them is asked for first, and no text that
/// uses `budget` stands outside a function that has one (issue #143).
struct RecursiveGroup {

    /// The generators of its types by type name. They call each other's
    /// functions with `RecursiveGeneratorEmitter.recursionPoint`.
    let expressions: [String: String]
    /// The same for every type: one that adds bounds the integers of all it is
    /// made of, so also of those that lead back to it.
    let integers: IntegerRange

    private var typeNamesByFunction: [String: String] {
        Dictionary(expressions.keys.sorted().map { typeName in
            (RecursiveGeneratorEmitter.helperName(for: typeName, integers: integers), typeName)
        }) { first, _ in first }
    }

    /// The types whose generators call each other in a circle with no list, set
    /// or optional around any of the calls. Drawing from one would never end. An
    /// enum with a case that ends the circle is one too, because its generator
    /// can't be told to pick that case at the last level.
    ///
    /// Not the types that merely call one of these. Without it they may still be
    /// made in another way, and if not, their reason is that type.
    func endlessTypes() -> Set<String> {
        let typeNames = typeNamesByFunction
        let called = expressions.mapValues { expression in
            Set(RecursiveGeneratorEmitter.recursionPoints(in: expression, bareOnly: true).compactMap { typeNames[$0] })
        }
        return Set(expressions.keys.filter { start in
            var reached: Set<String> = []
            var unread = called[start] ?? []
            while let next = unread.popFirst() {
                if next == start { return true }
                if reached.insert(next).inserted { unread.formUnion(called[next] ?? []) }
            }
            return false
        })
    }

    func helpers() -> [String: RecursiveHelper] {
        let typeNames = typeNamesByFunction
        return Dictionary(uniqueKeysWithValues: expressions.map { typeName, expression in
            let helper = RecursiveHelper(
                name: RecursiveGeneratorEmitter.helperName(for: typeName, integers: integers),
                declaration: RecursiveGeneratorEmitter.declaration(
                    typeName: typeName,
                    expression: expression,
                    calling: typeNames,
                    integers: integers
                )
            )
            return (typeName, helper)
        })
    }
}
