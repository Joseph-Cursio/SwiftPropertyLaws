import PropertyLawCore
import PropertyLawSyntaxSupport
import SwiftSyntax

/// What a generated test can use of a dependency's declaration.
///
/// The test imports a dependency plainly, and `@testable` only the target. So
/// it reaches what is public, and nothing that Swift writes by itself: the
/// initializer that a struct gets for free is internal (issue #149).
enum DependencyInterface {

    /// The access level of a declaration, `internal` if only some modules may
    /// use it: `@_spi(Testing)`, or `@available(*, unavailable)`.
    ///
    /// A type that only macOS doesn't have keeps its level. Discovery runs on
    /// macOS, and the tests of such a package somewhere else.
    ///
    /// - Parameter extensionAccess: the level written on the extension that it
    ///   stands directly in. `public extension` makes what it holds public.
    static func access(
        of modifiers: DeclModifierListSyntax,
        _ attributes: AttributeListSyntax,
        inExtension extensionAccess: AccessLevel?
    ) -> AccessLevel {
        guard !names(in: attributes).contains("_spi"), !isUnavailable(attributes, on: ["*"]) else { return .internal }
        let levels = modifiers.lazy.filter { $0.detail == nil }.compactMap { AccessLevel(modifierName: $0.name.text) }
        return levels.first ?? extensionAccess ?? .implicit
    }

    /// Whether `members` have a `static func gen()` that a test can call.
    ///
    /// - Parameter isOnMainActor: whether the declaration around them is.
    static func hasGenerator(
        in members: MemberBlockSyntax,
        inExtension extensionAccess: AccessLevel?,
        isOnMainActor: Bool
    ) -> Bool {
        members.members.contains { member in
            guard let function = member.decl.as(FunctionDeclSyntax.self), function.name.text == "gen",
                  function.modifiers.contains(where: { $0.name.tokenKind == .keyword(.static) }) else { return false }
            return isPublic(access(of: function.modifiers, function.attributes, inExtension: extensionAccess))
                && canRunAnywhere(function.modifiers, function.attributes, isOnMainActor: isOnMainActor)
        }
    }

    /// The initializers in `members`. One that the test can't call counts as
    /// private, and isn't left out: another one may pass its arguments on to it.
    static func initializers(
        in members: MemberBlockSyntax,
        ofTypeWith typeAccess: AccessLevel,
        isOnMainActor: Bool
    ) -> [InitializerSignature] {
        members.members.flatMap { member -> [InitializerSignature] in
            guard let initializer = member.decl.as(InitializerDeclSyntax.self) else { return [] }
            let access = access(of: initializer.modifiers, initializer.attributes, inExtension: nil)
            // Whoever can name a package type can call its package initializer.
            let isUsable = (access == .package ? typeAccess == .package : isPublic(access))
                && canRunAnywhere(initializer.modifiers, initializer.attributes, isOnMainActor: isOnMainActor)
            let alone = MemberBlockSyntax(members: [member])
            return MemberBlockInspector.initializers(in: alone).map { found in
                InitializerSignature(
                    parameters: found.parameters,
                    isFailable: found.isFailable,
                    isThrowing: found.isThrowing,
                    assertsPrecondition: found.assertsPrecondition,
                    delegatesToSelf: found.delegatesToSelf,
                    accessLevel: isUsable ? access : .private
                )
            }
        }
    }

    static func enumCases(in members: MemberBlockSyntax) -> [EnumCase] {
        MemberBlockInspector.enumCases(in: MemberBlockSyntax(members: members.members.filter { member in
            guard let found = member.decl.as(EnumCaseDeclSyntax.self) else { return false }
            return !names(in: found.attributes).contains("_spi") && !isUnavailable(found.attributes, on: ["*", "macOS"])
        }))
    }

    static func isPublic(_ access: AccessLevel) -> Bool {
        [.public, .open, .package].contains(access)
    }

    /// Whether a test's `gen` closure can call a function or initializer: it is
    /// there on macOS, and not on the main actor.
    private static func canRunAnywhere(
        _ modifiers: DeclModifierListSyntax,
        _ attributes: AttributeListSyntax,
        isOnMainActor: Bool
    ) -> Bool {
        let isNonisolated = modifiers.contains { $0.name.tokenKind == .keyword(.nonisolated) }
        return !isUnavailable(attributes, on: ["macOS"]) && !names(in: attributes).contains("MainActor")
            && (!isOnMainActor || isNonisolated)
    }

    private static func names(in attributes: AttributeListSyntax) -> [String] {
        attributes.compactMap { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription }
    }

    /// Whether one of `attributes` is `@available(tvOS, unavailable)`, for one of
    /// `platforms`. A type that isn't there on tvOS alone can still be tested.
    private static func isUnavailable(_ attributes: AttributeListSyntax, on platforms: Set<String>) -> Bool {
        attributes.contains { element in
            guard let arguments = element.as(AttributeSyntax.self)?.arguments?.as(AvailabilityArgumentListSyntax.self)
            else { return false }
            let words = arguments.compactMap { $0.argument.as(TokenSyntax.self)?.text }
            return words.contains("unavailable") && !platforms.isDisjoint(with: words)
        }
    }
}
