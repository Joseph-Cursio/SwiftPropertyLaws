/// Emits the depth-budgeted `func` that generates a **self-referential** type.
///
/// ## Why a function, when everything else is inlined
///
/// `GeneratorResolver`'s contract is that a nested custom type is *inlined* —
/// the emitted stub is self-contained and needs no generated `gen()` methods.
/// Recursion is the one shape where that is impossible: an expression cannot
/// contain itself. So a recursive type gets a named helper, the plan renders as
/// a call to it, and `GeneratorPlan.supportingDeclarations` carries the `func`
/// up to whoever writes the stub.
///
/// ## The shape, and the trap that dictates it
///
/// ```swift
/// func __genDirectoryNode(_ budget: Int) -> Generator<DirectoryNode, AnySequence<Any>> {
///     if budget <= 0 {
///         return zip(…, Gen<[DirectoryNode]>.always([]))   // base: recursion collapsed
///         .map { DirectoryNode(name: $0, children: $1) }.eraseToAny()
///     }
///     return zip(…, __genDirectoryNode(budget - 1).array(of: 0...8))
///     .map { DirectoryNode(name: $0, children: $1) }.eraseToAny()
/// }
/// ```
///
/// The `if budget <= 0` must be a **real early return**, not a ternary inside
/// the expression. `Gen.array(of:)` evaluates its element generator eagerly, so
/// `.array(of: budget > 0 ? 0...8 : 0...0)` still constructs
/// `__genDirectoryNode(budget - 1)` in order to pass it — which constructs
/// `__genDirectoryNode(budget - 2)`, and so on past zero. That is an infinite
/// loop at generator-*construction* time, before a single value is drawn, and
/// it does not announce itself as a recursion bug: the stub simply hangs.
///
/// Each arm's continuation lines move to the column of its `return`, 8 and 4,
/// as `ExpressionLayout` has every site that places an expression do.
///
/// `eraseToAny()` on both arms is what makes the return type nameable.
/// `Generator` is generic over its shrink sequence as well as its value, and
/// the two arms have structurally different shrinkers, so without erasure the
/// function has no single spellable return type.
///
/// ## Scope, set by measurement
///
/// Only recursion that sits under a **collection or optional wrapper** is
/// emitted — `[Self]`, `Self?`, `Set<Self>`, `[K: Self]` — because the wrapper
/// is what supplies the base-case terminal (`[]`, `nil`). That is not a
/// convenient subset: a brace-matched scan of swift-foundation, swift-syntax,
/// swift-argument-parser/nio and SwiftProjectLint (~1,840 files) found exactly
/// two genuinely recursive data types, `DirectoryNode.children: [DirectoryNode]`
/// and `CommandInfoV0.subcommands: [CommandInfoV0]?`, and **both** are of this
/// shape. Zero self-referential `indirect enum`s.
///
/// A bare `case add(Expr, Expr)` payload has no wrapper to collapse, so its
/// base arm would have to be built from the type's non-recursive cases —
/// `EnumCaseEmitter`'s job, not this one. Those stay `.todo`, which is the same
/// answer as before rather than a regression.
public enum RecursiveGeneratorEmitter {

    /// The helper name for `typeName`. Double-underscored and type-qualified so
    /// it cannot collide with anything in the stub's scope or with a second
    /// recursive type in the same stub. A type drawn with bounded integers has
    /// a second helper: one file can need both, for a type that adds and for
    /// one that doesn't.
    public static func helperName(for typeName: String, integers: IntegerRange = .full) -> String {
        (integers == .bounded ? "__boundedGen" : "__gen") + typeName.split(separator: ".").joined()
    }

    /// Foundation-free `replacingOccurrences`. `PropertyLawCore` imports no
    /// Foundation on purpose — the module's zero-dependency footprint is a
    /// shipped property of the package, not an accident — so this walks the
    /// string directly rather than pulling the framework in for one call.
    static func replacing(_ needle: String, with replacement: String, in haystack: String) -> String {
        guard !needle.isEmpty else { return haystack }
        let needleChars = Array(needle)
        let chars = Array(haystack)
        var out = ""
        var index = 0
        while index < chars.count {
            if index + needleChars.count <= chars.count,
               Array(chars[index..<(index + needleChars.count)]) == needleChars {
                out += replacement
                index += needleChars.count
            } else {
                out.append(chars[index])
                index += 1
            }
        }
        return out
    }

    /// The call this type's recursion points render as, inside the helper body.
    public static func recursionPoint(for typeName: String, integers: IntegerRange = .full) -> String {
        "\(helperName(for: typeName, integers: integers))(budget - 1)"
    }

    /// Whether `expression` refers back to `typeName` — i.e. the strategy
    /// resolved a member to this type's own recursion point.
    ///
    /// A string test rather than a walk over `GeneratorPlan`, because the plan
    /// tree does not survive the strategy layer: `MemberSpec.generatorExpression`
    /// is a `String`, so by the time `GeneratorResolver.derive` has a composed
    /// generator the structure has already been rendered. The marker is
    /// double-underscored and type-qualified precisely so this test cannot
    /// match anything a user wrote.
    public static func isRecursive(
        expression: String,
        typeName: String,
        integers: IntegerRange = .full
    ) -> Bool {
        expression.contains(recursionPoint(for: typeName, integers: integers))
    }

    /// The base arm: `expression` with every recursion point collapsed to the
    /// empty form its wrapper implies. `nil` when a recursion point survives
    /// the rewrite — a bare self-reference with no wrapper to terminate it,
    /// which stays `.todo` exactly as before.
    static func baseArm(expression: String, typeName: String, integers: IntegerRange = .full) -> String? {
        let point = recursionPoint(for: typeName, integers: integers)
        var out = expression
        // Order matters: the longest wrapper suffix must be tried first, or
        // `.array(of: 0...8)` would be left dangling after a shorter match.
        let collapses: [(suffix: String, terminal: String)] = [
            (".array(of: 0...8).optional", "Gen<[\(typeName)]?>.always(nil)"),
            (".array(of: 0...8)", "Gen<[\(typeName)]>.always([])"),
            (".set(ofAtMost: 0...8)", "Gen<Set<\(typeName)>>.always([])"),
            (".optional", "Gen<\(typeName)?>.always(nil)"),
        ]
        for (suffix, terminal) in collapses {
            out = replacing(point + suffix, with: terminal, in: out)
        }
        // A recursion point with no recognized wrapper cannot be terminated.
        guard !out.contains(point) else { return nil }
        return out
    }

    /// Build the `func` declaration, or `nil` when the recursion has no
    /// wrapper to terminate it (see the scope note above).
    ///
    /// - Parameters:
    ///   - typeName: the recursive type.
    ///   - expression: the type's own generator expression, in which its
    ///     recursion points have already been rendered as
    ///     `__genType(budget - 1)`.
    ///   - integers: the range `expression` draws its integers from.
    public static func declaration(
        typeName: String,
        expression: String,
        integers: IntegerRange = .full
    ) -> String? {
        guard isRecursive(expression: expression, typeName: typeName, integers: integers),
              let base = baseArm(expression: expression, typeName: typeName, integers: integers) else {
            return nil
        }
        let name = helperName(for: typeName, integers: integers)
        return """
            /// Depth-budgeted generator for the recursive type `\(typeName)`.
            /// The budget bounds tree depth; at zero the self-referential slots
            /// yield their empty form so construction terminates.
            func \(name)(_ budget: Int) -> Generator<\(typeName), AnySequence<Any>> {
                if budget <= 0 {
                    return \(ExpressionLayout.indentingContinuationLines(of: base, by: 8)).eraseToAny()
                }
                return \(ExpressionLayout.indentingContinuationLines(of: expression, by: 4)).eraseToAny()
            }
            """
    }
}
