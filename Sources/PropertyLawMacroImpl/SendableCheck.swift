import PropertyLawCore
import PropertyLawSyntaxSupport
import SwiftDiagnostics
import SwiftIfConfig
import SwiftSyntax
import SwiftSyntaxMacros

/// Warns about a class whose test can't compile because every check needs a
/// `Sendable` type, and Swift doesn't work that out for a class (issue #247).
///
/// The test is written all the same. A macro sees one declaration, and
/// `extension Buffer: Sendable {}` may stand beside it.
enum SendableCheck {

    /// **Only where it is an error.** In Swift 5 mode the test compiles, and a
    /// warning would stop a build that treats warnings as errors.
    static func warn(
        about declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) {
        guard let type = declaration.as(ClassDeclSyntax.self),
              isAnError(for: type, in: context.buildConfiguration),
              !mayBeSendable(type) else { return }
        context.diagnose(Diagnostic(
            node: declaration,
            message: PropertyLawDiagnostic.notSendable(typeName: type.name.text)
        ))
    }

    /// Whether it stops the build if the class isn't `Sendable`.
    ///
    /// A target can put every class on the main actor, which makes it
    /// `Sendable`. Macros aren't told so, but that setting turns
    /// `InferIsolatedConformances` on. So with that feature only a class that is
    /// `nonisolated` is certain, also in a target that turns on nothing else.
    ///
    /// Before Swift 6.3 the compiler says nothing about the target, and then
    /// nothing is certain. For a `@preconcurrency` class it only warns.
    private static func isAnError(for type: ClassDeclSyntax, in target: (any BuildConfiguration)?) -> Bool {
        guard let target, target.languageVersion >= VersionTuple(6),
              !ConformanceInspector.hasAttribute("preconcurrency", type) else { return false }
        if type.modifiers.contains(where: { $0.name.text == "nonisolated" }) { return true }
        return (try? target.hasFeature(name: "InferIsolatedConformances")) == false
    }

    /// `false` only if every name in the clause is known not to bring
    /// `Sendable`, and no attribute may: a global actor does, and so may a
    /// macro.
    private static func mayBeSendable(_ type: ClassDeclSyntax) -> Bool {
        ConformanceInspector.isOnMainActor(type)
            || ConformanceInspector.hasUnknownAttribute(type)
            || !ConformanceInspector.names(in: type.inheritanceClause)
                .allSatisfy(SendableNames.isKnownToLackSendable)
    }
}
