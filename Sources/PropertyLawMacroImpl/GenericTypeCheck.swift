import PropertyLawSyntaxSupport
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

/// Keeps every macro that writes a test from writing one for a generic type,
/// or for a type inside one. Nothing in the test would say what the parameters
/// are, and the target with the type in it, not a test file, would stop
/// building (issue #123).
enum GenericTypeCheck {

    /// Whether a test can name the type. Warns if not.
    ///
    /// `hasConcreteGenerator` is for a type whose own parameters its `gen()`
    /// fixes. It doesn't fix those of a type around it.
    static func passes(
        _ declaration: some DeclSyntaxProtocol,
        named name: String,
        in context: some MacroExpansionContext,
        hasConcreteGenerator: Bool = false
    ) -> Bool {
        let isGeneric = !GenericParameters.names(of: declaration).isEmpty && !hasConcreteGenerator
        let around = context.lexicalContext.lazy.compactMap(GenericParameters.openType(around:))
        guard let open = isGeneric ? name : around.first else { return true }
        context.diagnose(Diagnostic(
            node: declaration,
            message: PropertyLawDiagnostic.genericType(typeName: name, open: open)
        ))
        return false
    }
}
