import PropertyLawCore
import SwiftDiagnostics

/// Diagnostic messages emitted by the kit's macros. Each case
/// has a stable `MessageID.id` so users can suppress per-rule via
/// upstream tooling.
/// Diagnostic identity. The dynamic-message variant
/// `cannotDeriveGenerator(_:)` carries the strategist's reason verbatim
/// so the user sees the same text the discovery plugin would print.
internal enum PropertyLawDiagnostic: DiagnosticMessage {
    /// Macro applied to a non-type declaration (function, property,
    /// extension, etc.). The compiler accepts a peer macro on almost any
    /// declaration, so this error is the one the user sees. `macro` is the
    /// attached macro's name, without the `@`.
    case nonTypeDecl(macro: String)

    /// The decoratee conforms to no recognized stdlib protocol — nothing
    /// to emit.
    case noKnownConformance

    /// Generator derivation fell through to `.todo` — the macro will emit
    /// `<TypeName>.gen()` as a placeholder reference, which produces a
    /// compile error pointing at the missing symbol. PRD §5.7 telemetry
    /// requirement: surface which strategy was attempted and why.
    case cannotDeriveGenerator(reason: String)

    /// Nothing in the declaration makes the type `Equatable`, and the checks
    /// for these protocols need that. The macro writes them all the same,
    /// because an extension it can't see may add the conformance.
    case notEquatable(typeName: String, protocols: [String])

    /// The class doesn't say it is `Sendable`, which every check needs. The
    /// macro writes the test all the same, for the same reason.
    case notSendable(typeName: String)

    /// The type is generic, or inside the generic type `open`, so a test can't
    /// name it. Nothing is written.
    case genericType(typeName: String, open: String)

    /// `@Discoverable(group:)` was supplied a non-literal argument
    /// (variable ref, interpolated string, etc.). The discovery plugin
    /// only reads string literals at scan time — see `RoundTripFinder`
    /// — so the group would silently fail to bind. Surface a warning
    /// so the user knows to inline the literal.
    case discoverableGroupNotLiteral

    /// v2.5.0 — `@InteractionInvariantTests` decoratee has no
    /// recognized family-protocol conformance in its inheritance
    /// clause. Either the type doesn't conform to any of the five
    /// v2.3.0 family sub-protocols, or the conformance is declared
    /// in an extension outside the type's primary declaration (the
    /// macro can't see siblings). No peer is emitted.
    case noInteractionInvariantConformance

    /// v3.6.0 — `@ValueSemanticTests` on a type whose primary declaration's
    /// inheritance clause doesn't list `ValueSemantic` (or the conformance is
    /// declared in an extension the macro can't see). No peer is emitted.
    case noValueSemanticConformance

    /// v3.9.0 — `@DefensiveCopyTests` on a type whose primary declaration
    /// doesn't list `DefensiveCopy`.
    case noDefensiveCopyConformance

    /// v3.9.0 — `@StableIdentityTests` on a type whose primary declaration
    /// doesn't list `StableIdentity`.
    case noStableIdentityConformance

    var message: String {
        switch self {
        case .nonTypeDecl(let macro):
            return "@\(macro) must decorate a struct, class, enum, or actor."

        case .noKnownConformance:
            // Built from `KnownProtocol.allCases.declarationName` so the
            // list stays in sync as the kit adds protocols — past stale
            // versions of this string lagged v1.1 and v1.2 by months.
            let recognized = KnownProtocol.allCases
                .map(\.declarationName)
                .joined(separator: ", ")
            return "Type has no recognized stdlib protocol conformance — no "
                + "law checks emitted. Recognized protocols: \(recognized). "
                + "Conformances declared via extensions outside the type's "
                + "primary declaration aren't visible to the macro (it sees "
                + "only the decoratee's syntax); whole-module discovery "
                + "(PRD §5.3) handles those cases."

        case .cannotDeriveGenerator(let reason):
            return reason

        case let .notEquatable(typeName, protocols):
            return "\(typeName) doesn't declare Equatable, which the "
                + (protocols.count == 1 ? "check" : "checks")
                + " for \(protocols.joined(separator: ", ")) "
                + (protocols.count == 1 ? "needs" : "need")
                + ". The test compiles only if an extension or a protocol of your own adds it. "
                + "To silence this, declare it here and nowhere else."

        case .notSendable(let typeName):
            return "\(typeName) is a class that doesn't declare Sendable, which every check needs. "
                + "The test compiles only if an extension or a protocol of your own adds it. "
                + "To silence this, declare Sendable here and nowhere else, "
                + "or @unchecked Sendable if the compiler doesn't accept that."

        case let .genericType(typeName, open):
            return (open == typeName ? "\(typeName) is generic" : "\(typeName) is inside the generic type \(open)")
                + ", so no test is written. A check has to name a concrete type. "
                + "Write it by hand, with \(open)<…> filled in."

        case .discoverableGroupNotLiteral:
            return "@Discoverable(group:) requires a string literal — the "
                + "discovery plugin reads the value at scan time and can't "
                + "evaluate variable references or computed strings. "
                + "Replace with an inline string literal so the function is "
                + "matched by group-based round-trip discovery."

        case .noInteractionInvariantConformance:
            return "@InteractionInvariantTests requires the decoratee to "
                + "conform to one of the five v2.3.0 family protocols in its "
                + "primary declaration's inheritance clause: "
                + "CardinalityInvariant, ReferentialIntegrityInvariant, "
                + "BiconditionalInvariant, ConservationInvariant, "
                + "ActionIdempotenceInvariant (or the root InteractionInvariant). "
                + "Conformances declared via extensions outside the type's "
                + "primary declaration aren't visible to the macro."

        case .noValueSemanticConformance:
            return "@ValueSemanticTests requires the decoratee to conform to "
                + "ValueSemantic in its primary declaration's inheritance clause. "
                + "Conformances declared via extensions outside the type's "
                + "primary declaration aren't visible to the macro."

        case .noDefensiveCopyConformance:
            return "@DefensiveCopyTests requires the decoratee to conform to "
                + "DefensiveCopy in its primary declaration's inheritance clause. "
                + "Conformances declared via extensions outside the type's "
                + "primary declaration aren't visible to the macro."

        case .noStableIdentityConformance:
            return "@StableIdentityTests requires the decoratee to conform to "
                + "StableIdentity in its primary declaration's inheritance clause. "
                + "Conformances declared via extensions outside the type's "
                + "primary declaration aren't visible to the macro."
        }
    }

    var diagnosticID: MessageID {
        let id: String
        switch self {
        case .nonTypeDecl: id = "nonTypeDecl"
        case .noKnownConformance: id = "noKnownConformance"
        case .cannotDeriveGenerator: id = "cannotDeriveGenerator"
        case .notEquatable: id = "notEquatable"
        case .notSendable: id = "notSendable"
        case .genericType: id = "genericType"
        case .discoverableGroupNotLiteral: id = "discoverableGroupNotLiteral"
        case .noInteractionInvariantConformance: id = "noInteractionInvariantConformance"
        case .noValueSemanticConformance: id = "noValueSemanticConformance"
        case .noDefensiveCopyConformance: id = "noDefensiveCopyConformance"
        case .noStableIdentityConformance: id = "noStableIdentityConformance"
        }
        return MessageID(domain: "PropertyLawMacro", id: id)
    }

    var severity: DiagnosticSeverity {
        switch self {
        case .nonTypeDecl: return .error

        case .noKnownConformance, .cannotDeriveGenerator, .notEquatable, .notSendable, .genericType,
             .discoverableGroupNotLiteral,
             .noInteractionInvariantConformance,
             .noValueSemanticConformance,
             .noDefensiveCopyConformance,
             .noStableIdentityConformance:
            return .warning
        }
    }
}
