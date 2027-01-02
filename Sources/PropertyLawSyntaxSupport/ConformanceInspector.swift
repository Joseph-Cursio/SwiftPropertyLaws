import SwiftSyntax

/// What a declaration says about the protocols its type conforms to.
package enum ConformanceInspector {

    /// The names in an inheritance clause, one for each part of
    /// `Hashable & Sendable`, without generic arguments.
    ///
    /// `@unchecked`, `@retroactive`, `@preconcurrency`, `nonisolated` and
    /// parentheses don't change which protocol is meant, so they are left out.
    /// Anything else around a name stays, and makes it one that nobody knows.
    package static func names(in clause: InheritanceClauseSyntax?) -> [String] {
        (clause?.inheritedTypes ?? []).flatMap { names(in: $0.type) }
    }

    package static func names(in type: TypeSyntax) -> [String] {
        if let composition = type.as(CompositionTypeSyntax.self) {
            return composition.elements.flatMap { names(in: $0.type) }
        }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return names(in: only.type)
        }
        if let attributed = type.as(AttributedTypeSyntax.self), changesNothing(attributed) {
            return names(in: attributed.baseType)
        }
        // `~Copyable` takes something away.
        if type.is(SuppressedTypeSyntax.self) { return [] }
        if let member = type.as(MemberTypeSyntax.self) {
            return names(in: member.baseType).map { "\($0).\(name(of: member.name))" }
        }
        if let identifier = type.as(IdentifierTypeSyntax.self) { return [name(of: identifier.name)] }
        return [type.trimmedDescription]
    }

    /// A name without the backticks it may be written in.
    package static func name(of token: TokenSyntax) -> String {
        token.text.filter { $0 != "`" }
    }

    /// Whether Swift makes the type `Equatable` by itself. It does for an enum
    /// that has cases, none of them with associated values, and for a
    /// distributed actor.
    package static func isEquatableByItself(_ declaration: some DeclGroupSyntax) -> Bool {
        if declaration.is(EnumDeclSyntax.self) {
            let cases = MemberBlockInspector.enumCases(in: declaration.memberBlock)
            return !cases.isEmpty && cases.allSatisfy(\.associatedValues.isEmpty)
        }
        return declaration.is(ActorDeclSyntax.self)
            && declaration.modifiers.contains { $0.name.text == "distributed" }
    }

    /// Whether the type may have conformances, or cases, that the declaration
    /// doesn't show: an attached macro can add an extension, and a case inside
    /// `#if` is there only sometimes.
    package static func mayHideSomething(_ declaration: some DeclGroupSyntax) -> Bool {
        hasUnknownAttribute(declaration)
            || (declaration.is(EnumDeclSyntax.self) && declaration.memberBlock.members.contains(where: hidesCases))
    }

    /// Whether one of the attributes may be a macro, or a global actor, that
    /// nobody knows. Swift's own that start with an underscore, such as
    /// `@_spi`, go on with a small letter. `@_Store` is somebody's type.
    package static func hasUnknownAttribute(_ declaration: some DeclGroupSyntax) -> Bool {
        declaration.attributes.contains { element in
            guard let attribute = element.as(AttributeSyntax.self) else { return true }
            let name = name(of: attribute)
            if name.hasPrefix("_"), name.dropFirst().first?.isLowercase == true { return false }
            return !harmlessAttributes.contains(name)
        }
    }

    /// Whether `@MainActor` is written on the declaration. It makes a class
    /// `Sendable`, and on a protocol or a superclass it does so too.
    package static func isOnMainActor(_ declaration: some DeclGroupSyntax) -> Bool {
        hasAttribute("MainActor", declaration)
    }

    /// Whether the attribute is written on the declaration, outside `#if`.
    package static func hasAttribute(_ name: String, _ declaration: some DeclGroupSyntax) -> Bool {
        declaration.attributes.contains { $0.as(AttributeSyntax.self).map(self.name(of:)) == name }
    }

    /// An attribute's name. The main actor's may have its module in front.
    private static func name(of attribute: AttributeSyntax) -> String {
        let name = attribute.attributeName.trimmedDescription
        return ["Swift.MainActor", "_Concurrency.MainActor"].contains(name) ? "MainActor" : name
    }

    private static func hidesCases(_ member: MemberBlockItemSyntax) -> Bool {
        guard let condition = member.decl.as(IfConfigDeclSyntax.self) else { return false }
        return condition.clauses.contains { clause in
            guard case .decls(let members)? = clause.elements else { return false }
            return members.contains { $0.decl.is(EnumCaseDeclSyntax.self) || hidesCases($0) }
        }
    }

    private static func changesNothing(_ type: AttributedTypeSyntax) -> Bool {
        type.specifiers.allSatisfy { $0.trimmedDescription == "nonisolated" }
            && type.attributes.allSatisfy { ["@unchecked", "@retroactive", "@preconcurrency"]
                .contains($0.trimmedDescription)
            }
    }

    /// Swift's own attributes for types, and the macros that are known not to
    /// make a type `Equatable`.
    private static let harmlessAttributes: Set<String> = [
        "available", "DebugDescription", "dynamicCallable", "dynamicMemberLookup", "frozen", "globalActor", "main",
        "MainActor", "nonobjc", "objc", "objcMembers", "Observable", "preconcurrency", "propertyWrapper",
        "resultBuilder", "Suite", "usableFromInline",
        "DefensiveCopyTests", "InteractionInvariantTests", "PropertyLawSuite", "StableIdentityTests",
        "ValueSemanticTests",
    ]
}
