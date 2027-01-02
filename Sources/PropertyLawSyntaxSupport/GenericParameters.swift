import SwiftSyntax

/// Which types are generic, and what fixes their parameters.
///
/// A generated test names its type by itself, as in `for: Tagged.self`. For a
/// generic type Swift then can't tell what the parameter is, and the test
/// target doesn't build (issue #123).
package enum GenericParameters {

    /// The names of the parameters in the declaration's `<…>`.
    package static func names(of node: some SyntaxProtocol) -> [String] {
        let clause = Syntax(node).asProtocol(WithGenericParametersSyntax.self)?.genericParameterClause
        return (clause?.parameters ?? []).map { ConformanceInspector.name(of: $0.name) }
    }

    /// `Item == Int` in a `where` clause: a name, and the names in what it equals.
    package struct SameType: Hashable {
        package let name: String
        package let others: Set<String>
    }

    package static func sameTypes(in clause: GenericWhereClauseSyntax?) -> [SameType] {
        (clause?.requirements ?? []).flatMap { item -> [SameType] in
            guard let requirement = item.requirement.as(SameTypeRequirementSyntax.self) else { return [] }
            let sides = [Syntax(requirement.leftType), Syntax(requirement.rightType)]
            return zip(sides, sides.reversed()).compactMap { side, other in
                guard let name = side.as(IdentifierTypeSyntax.self), name.genericArgumentClause == nil else {
                    return nil
                }
                return SameType(name: ConformanceInspector.name(of: name.name), others: identifiers(in: other))
            }
        }
    }

    /// Whether `sameTypes` say what every one of `parameters` is. `Key == Value`
    /// says it of neither.
    package static func areFixed(_ parameters: [String], by sameTypes: [SameType]) -> Bool {
        var open = Set(parameters)
        var wasFixed = true
        while wasFixed {
            let fixed = open.filter { name in
                sameTypes.contains { $0.name == name && $0.others.isDisjoint(with: open) }
            }
            open.subtract(fixed)
            wasFixed = !fixed.isEmpty
        }
        return open.isEmpty
    }

    /// Whether a `static func gen()` here makes the generic type with its
    /// parameters fixed, as in `static func gen() -> … where Item == Int`. Then
    /// Swift can tell the parameters from the generator, and the test compiles.
    package static func haveConcreteGenerator(in members: MemberBlockSyntax, areFixedAround: Bool) -> Bool {
        members.members.contains { member in
            guard let function = member.decl.as(FunctionDeclSyntax.self), function.name.text == "gen",
                  function.modifiers.contains(where: { $0.name.tokenKind == .keyword(.static) }) else { return false }
            return areFixedAround || !sameTypes(in: function.genericWhereClause).isEmpty
        }
    }

    /// The name of `node`, a declaration around a type, if it leaves a generic
    /// parameter open.
    ///
    /// An extension shows only the name of its type. So one without a `where`
    /// clause counts as open only if that is one of `ofKnownTypes`. A clause
    /// that fixes at least one parameter may fix all of them.
    package static func openType(around node: Syntax) -> String? {
        guard let found = node.as(ExtensionDeclSyntax.self) else {
            guard !names(of: node).isEmpty else { return nil }
            return node.asProtocol(NamedDeclSyntax.self).map { ConformanceInspector.name(of: $0.name) }
        }
        let name = found.extendedType.trimmedDescription.filter { $0 != "`" }
        // `Box<Int>`, `[Int]` and `Int?`.
        guard !name.contains(where: { "<[?".contains($0) }) else { return nil }
        let sameTypes = sameTypes(in: found.genericWhereClause)
        let parts = name.split(separator: ".").map(String.init)
        let bareName = parts.last ?? ""
        // `Shop.Task` is Shop's, and a bare `Task` may well be the module's own.
        let isStandard = parts.count == 1
            ? !oftenOnesOwn.contains(bareName)
            : parts.count == 2 && modulesOfKnownTypes.contains(parts[0])
        if isStandard, let parameters = ofKnownTypes[bareName] {
            let isFixed = parameters.isEmpty ? !sameTypes.isEmpty : areFixed(parameters, by: sameTypes)
            return isFixed ? nil : bareName
        }
        return found.genericWhereClause != nil && sameTypes.isEmpty ? name : nil
    }

    private static let modulesOfKnownTypes: Set<String> = [
        "Swift", "_Concurrency", "_StringProcessing", "Foundation",
    ]

    /// Known names that apps use for types of their own. Warning about a type in
    /// `extension Task` took the test from one that had it.
    private static let oftenOnesOwn: Set<String> = ["Measurement", "Predicate", "Result", "Task"]

    private static func identifiers(in node: Syntax) -> Set<String> {
        Set(node.tokens(viewMode: .sourceAccurate).compactMap { token in
            guard case .identifier = token.tokenKind else { return nil }
            return ConformanceInspector.name(of: token)
        })
    }

    /// The generic types of Swift and Foundation that code is likely to extend,
    /// with their parameters, read from the macOS SDK's `.swiftinterface` files.
    /// These modules come without sources. Where the list gives no parameters,
    /// it isn't known what would fix them.
    ///
    /// A type missing here costs a test that doesn't compile. One that is here
    /// by mistake costs the checks of the types declared inside it.
    package static let ofKnownTypes: [String: [String]] = [
        "Array": ["Element"], "ArraySlice": ["Element"], "ContiguousArray": ["Element"], "Set": ["Element"],
        "Dictionary": ["Key", "Value"], "KeyValuePairs": ["Key", "Value"], "Optional": ["Wrapped"],
        "Result": ["Success", "Failure"], "Range": ["Bound"], "ClosedRange": ["Bound"],
        "PartialRangeFrom": ["Bound"], "PartialRangeThrough": ["Bound"], "PartialRangeUpTo": ["Bound"],
        "AnyCollection": ["Element"], "AnyIterator": ["Element"], "AnySequence": ["Element"],
        "CollectionOfOne": ["Element"], "EmptyCollection": ["Element"], "Task": ["Success", "Failure"],
        "AsyncStream": ["Element"], "AsyncThrowingStream": ["Element", "Failure"], "Slice": ["Base"],
        "ReversedCollection": ["Base"], "Measurement": ["UnitType"], "SortDescriptor": ["Compared"],
        "CollectionDifference": [], "EnumeratedSequence": [], "InlineArray": [], "JoinedSequence": [], "KeyPath": [],
        "KeyedDecodingContainer": [], "KeyedEncodingContainer": [], "LazyFilterSequence": [], "LazyMapSequence": [],
        "LazySequence": [], "PartialKeyPath": [], "Predicate": [], "RangeSet": [], "ReferenceWritableKeyPath": [],
        "Regex": [], "Repeated": [], "SIMD2": [], "SIMD3": [], "SIMD4": [], "StrideThrough": [], "StrideTo": [],
        "TaskGroup": [], "TaskLocal": [], "ThrowingTaskGroup": [], "UnsafeBufferPointer": [],
        "UnsafeMutableBufferPointer": [], "UnsafeMutablePointer": [], "UnsafePointer": [], "Unmanaged": [],
        "WritableKeyPath": [], "Zip2Sequence": [],
    ]
}
