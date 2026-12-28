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
///     return zip(…, __genDirectoryNode(budget - 1).array(of: 0...2))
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
/// ## Why its lists are short
///
/// The budget bounds how deep a value goes, not how large it is. With up to 8
/// children on every level a `DirectoryNode` held about 1,400 nodes, and one
/// `Equatable` test ran for four minutes. So a list that leads back to the type
/// holds at most 2 inside the helper (`shorteningRecursiveLists`). With that a
/// list of up to 8 `__genDirectoryNode(4)` holds about 20 nodes, takes a few
/// seconds to test, and reaches the full depth in seven draws of ten.
///
/// ## Scope, set by measurement
///
/// Only recursion that sits under a **collection or optional wrapper** is
/// emitted — `[Self]`, `Self?`, `Set<Self>`, `[K: [Self]]` — because the wrapper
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
    /// one that doesn't. The dots of a nested type and the backticks of an
    /// escaped name can't be part of a function's name.
    public static func helperName(for typeName: String, integers: IntegerRange = .full) -> String {
        (integers == .bounded ? "__boundedGen" : "__gen") + typeName.filter { $0 != "." && $0 != "`" }
    }

    /// The call this type's recursion points render as, inside the helper body.
    public static func recursionPoint(for typeName: String, integers: IntegerRange = .full) -> String {
        helperName(for: typeName, integers: integers) + recursiveArgument
    }

    private static let recursiveArgument = "(budget - 1)"

    /// Whether `expression` refers back to `typeName` — i.e. the strategy
    /// resolved a member to this type's own recursion point.
    ///
    /// A string test rather than a walk over `GeneratorPlan`, because the plan
    /// tree does not survive the strategy layer: `MemberSpec.generatorExpression`
    /// is a `String`, so by the time `GeneratorResolver` has a composed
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

    /// The wrappers with an empty form. The longest comes first, or
    /// `.array(of: 0...8)` would leave a dangling `.optional`.
    private static let wrappers = [
        ".array(of: 0...8).optional", ".array(of: 0...8)", ".set(ofAtMost: 0...8)", ".optional"
    ]

    /// What a slot of `wrapper` around `typeName` holds at the last level.
    private static func terminal(of wrapper: String, around typeName: String) -> String {
        switch wrapper {
        case ".optional": "Gen<\(typeName)?>.always(nil)"
        case ".set(ofAtMost: 0...8)": "Gen<Set<\(typeName)>>.always([])"
        case ".array(of: 0...8)": "Gen<[\(typeName)]>.always([])"
        default: "Gen<[\(typeName)]?>.always(nil)"
        }
    }

    /// `expression` with `rewrite`'s text for each recursion point in it. That
    /// gets the name of the function and the wrapper that follows the call, or
    /// nil if none does. Its text stands for both.
    ///
    /// One pass, whatever the number of types: a syntax tree can have hundreds
    /// that lead back to each other.
    private static func rewritingRecursionPoints(
        in expression: String,
        _ rewrite: (_ helper: String, _ wrapper: String?) -> String
    ) -> String {
        let pieces = expression.split(separator: recursiveArgument, omittingEmptySubsequences: false)
        var out = ""
        var rest = pieces[0]
        for piece in pieces.dropFirst() {
            // By what can stand before a call, not by what a name is made of:
            // Swift takes `🌳` and `Col·lecció` as names too.
            let helper = rest.reversed().prefix { !" \n(,[{:".contains($0) }.reversed()
            let wrapper = wrappers.first(where: piece.hasPrefix)
            out += rest.dropLast(helper.count)
            out += rewrite(String(helper), wrapper)
            rest = piece.dropFirst(wrapper?.count ?? 0)
        }
        return out + rest
    }

    /// The functions that `expression` calls from inside another one's body.
    ///
    /// - Parameter bareOnly: whether to leave out the calls that a wrapper with
    ///   an empty form follows.
    static func recursionPoints(in expression: String, bareOnly: Bool = false) -> Set<String> {
        var helpers: Set<String> = []
        _ = rewritingRecursionPoints(in: expression) { helper, wrapper in
            if wrapper == nil || !bareOnly { helpers.insert(helper) }
            return ""
        }
        return helpers
    }

    /// The base arm: `expression` with every recursion point collapsed to the
    /// empty form its wrapper implies. `nil` when a recursion point survives
    /// the rewrite — a bare self-reference with no wrapper to terminate it,
    /// which stays `.todo` exactly as before.
    static func baseArm(expression: String, typeName: String, integers: IntegerRange = .full) -> String? {
        let name = helperName(for: typeName, integers: integers)
        var canEnd = true
        let out = rewritingRecursionPoints(in: expression) { helper, wrapper in
            if helper == name, let wrapper { return terminal(of: wrapper, around: typeName) }
            if helper == name { canEnd = false }
            return helper + recursiveArgument + (wrapper ?? "")
        }
        return canEnd ? out : nil
    }

    /// `expression` with every list, set and dictionary of something that a
    /// helper makes cut to at most 2 elements. Any other keeps its 8.
    ///
    /// **Any helper, not only this type's own.** A topic that holds subtopics
    /// and comments, where a comment holds replies, has a list of comments on
    /// every level. **And anywhere inside the element:** `[[Node]]`, or a list
    /// of `Edge` where an `Edge` holds `[Node]`, multiplies the size as well.
    static func shorteningRecursiveLists(in expression: String) -> String {
        var out = expression
        for wrapper in [".array(of: 0...", ".set(ofAtMost: 0...", ".dictionary(ofAtMost: 0..."] {
            let pieces = out.split(separator: "\(wrapper)8)", omittingEmptySubsequences: false)
            out = pieces.dropFirst().reduce(into: String(pieces[0])) { text, piece in
                let limit = callsAHelper(lastExpression(of: text)) ? 2 : 8
                text += "\(wrapper)\(limit))\(piece)"
            }
        }
        return out
    }

    private static func callsAHelper(_ expression: Substring) -> Bool {
        [IntegerRange.full, .bounded].contains { expression.contains(helperName(for: "", integers: $0)) }
    }

    /// The expression that `text` ends with: what a method call written next
    /// would be called on. In `zip(a, b.map { $0 }` that is `b.map { $0 }`.
    private static func lastExpression(of text: String) -> Substring {
        var depth = 0
        for index in text.indices.reversed() {
            switch text[index] {
            case ")", "]", "}":
                depth += 1

            case "(", "[", "{":
                if depth == 0 { return text[text.index(after: index)...] }
                depth -= 1

            case "," where depth == 0:
                return text[text.index(after: index)...]

            default:
                continue
            }
        }
        return text[...]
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
        return function(
            making: typeName,
            lastLevel: base,
            otherLevels: expression,
            integers: integers
        )
    }

    /// The `func` for one type of a `RecursiveGroup` that can be made.
    ///
    /// **A call without a wrapper passes on the whole budget.** A folder that
    /// holds entries, each of which may be a folder, is as deep as a folder that
    /// holds folders. The entry in between would cost it half its levels. It
    /// ends all the same, because a group in which such calls lead around in a
    /// circle gets no functions (`RecursiveGroup.endlessTypes`).
    ///
    /// - Parameters:
    ///   - expression: the type's own generator expression.
    ///   - typeNames: the types of the group, by the name of their function.
    static func declaration(
        typeName: String,
        expression: String,
        calling typeNames: [String: String],
        integers: IntegerRange
    ) -> String {
        function(
            making: typeName,
            lastLevel: rewritingRecursionPoints(in: expression) { helper, wrapper in
                guard let wrapper, let called = typeNames[helper] else { return "\(helper)(budget)" }
                return terminal(of: wrapper, around: called)
            },
            otherLevels: rewritingRecursionPoints(in: expression) { helper, wrapper in
                wrapper.map { helper + recursiveArgument + $0 } ?? "\(helper)(budget)"
            },
            integers: integers
        )
    }

    private static func function(
        making typeName: String,
        lastLevel: String,
        otherLevels: String,
        integers: IntegerRange
    ) -> String {
        let name = helperName(for: typeName, integers: integers)
        let lastArm = shorteningRecursiveLists(in: lastLevel)
        let otherArm = shorteningRecursiveLists(in: otherLevels)
        return """
            /// Depth-budgeted generator for the recursive type `\(typeName)`.
            /// The budget bounds tree depth; at zero the self-referential slots
            /// yield their empty form so construction terminates.
            func \(name)(_ budget: Int) -> Generator<\(typeName), AnySequence<Any>> {
                if budget <= 0 {
                    return \(ExpressionLayout.indentingContinuationLines(of: lastArm, by: 8)).eraseToAny()
                }
                return \(ExpressionLayout.indentingContinuationLines(of: otherArm, by: 4)).eraseToAny()
            }
            """
    }
}
