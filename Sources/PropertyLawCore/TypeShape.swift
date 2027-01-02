/// The syntax-agnostic description of a type that `DerivationStrategist`
/// consumes — and the stored-property record it is built from.
///
/// Split out of `DerivationStrategy.swift` to keep that file under the 400-line
/// lint, following the `RawType.swift` and `DerivationStrategist+TodoReason.swift` precedent. This is
/// the *input* half of the strategist; `DerivationStrategy` is the output half.

/// Stored property declared on a struct/class type — name + source-declared
/// type spelling. The macro and discovery plugin produce `[StoredMember]`
/// from SwiftSyntax independently; `DerivationStrategist` reads it for the
/// memberwise-Arbitrary strategy. Members whose type spelling doesn't
/// resolve to a `RawType` are still listed here — the strategist filters
/// and falls through to `.todo` if any one fails.
public struct StoredMember: Sendable, Equatable {
    public let name: String
    public let typeName: String
    /// Access level as declared on the property. Governs the access level of
    /// the initializer Swift synthesizes, and so whether the memberwise
    /// strategy's emitted call can compile at all — see `AccessLevel` and
    /// `Collection.synthesizedMemberwiseInitAccess`.
    ///
    /// Defaults to `.internal`, which is both Swift's implicit level and the
    /// back-compatible value: a caller building shapes without access
    /// information gets exactly the pre-existing behaviour.
    public let accessLevel: AccessLevel
    /// What else shows the type of a property that is written without one. Only
    /// a scan of the other declarations can read it.
    package var clue: TypeClue?

    /// A property may have all three: `@Draft var status = Status.open`.
    package struct TypeClue: Sendable, Equatable {
        package var wrapper: Wrapper?
        /// The value, `Status.open`, if it looks like the case of an enum.
        package var enumCase: EnumCaseName?
        /// Whether `typeName` is the one that the value calls. `Page(items:
        /// [1])` doesn't say so if `Page` is generic.
        package var isCalled = false

        package init() {
            // Every part has a default, and a reader sets the ones it finds.
        }
    }

    /// An attribute that may be a property wrapper, and so choose the type.
    package struct Wrapper: Sendable, Equatable {
        package let name: String
        /// What the value shows if the wrapper takes a value of any type.
        package let typeIfGeneric: String?
        /// The same if nothing is known of the wrapper. The 12 of `@ScaledMetric
        /// var size = 12` is a `Double`, so a whole number shows nothing.
        package let typeIfUnknown: String?

        package init(name: String, typeIfGeneric: String?, typeIfUnknown: String?) {
            self.name = name
            self.typeIfGeneric = typeIfGeneric
            self.typeIfUnknown = typeIfUnknown
        }
    }

    package struct EnumCaseName: Sendable, Equatable {
        package let type: String
        package let name: String
        /// Whether values follow it, as in `Shape.circle(radius: 1)`.
        package let hasValues: Bool

        package init(type: String, name: String, hasValues: Bool) {
            self.type = type
            self.name = name
            self.hasValues = hasValues
        }
    }

    public init(name: String, typeName: String, accessLevel: AccessLevel = .implicit) {
        self.name = name
        self.typeName = typeName
        self.accessLevel = accessLevel
    }

    /// The `typeName` of a property that is written without a type and whose
    /// initial value doesn't show it, as in `var id = makeID()`. Swift allows no
    /// stored property of this written type, so it can't be mistaken for one.
    public static let unknownTypeName = "_"
}

/// Syntax-agnostic shape of a type declaration — built from SwiftSyntax
/// by the macro impl and the discovery plugin separately, consumed by
/// `DerivationStrategist` to choose a strategy.
public struct TypeShape: Sendable, Equatable, ScannedDeclaration {
    public enum Kind: String, Sendable, Equatable {
        case `struct`, `class`, `enum`, `actor`
    }

    public let name: String
    public let kind: Kind
    /// Access level declared on the type itself, as distinct from its members.
    ///
    /// A `private` or `fileprivate` type cannot be *named* from another file at
    /// all, so a generated suite for one can't say `for: Thing.self` — and
    /// unlike an `internal` type, `@testable import` does not promote it. The
    /// discovery plugin drops such types rather than emitting a suite that
    /// cannot compile; the peer macro, expanding in the same file, is
    /// unaffected. Defaults to `.implicit` for callers that don't track it.
    public let accessLevel: AccessLevel
    /// Inheritance-clause type names verbatim, in source order. Used to
    /// detect `CaseIterable`, `RawRepresentable` raw types, and (in
    /// future M3.5) member-conformance scanning.
    public let inheritedTypes: [String]
    /// Whether the user explicitly provides a `gen()` static method on
    /// the type or via an extension in the same file. The macro/plugin
    /// determines this from the surrounding source; the strategist
    /// honors it as the highest-priority strategy (Strategy A from
    /// PRD §5.7).
    public let hasUserGen: Bool
    /// Stored properties seen in the type's primary declaration, in
    /// source order. Empty for enums, actors, and any type whose
    /// primary body the macro/scanner couldn't see (e.g. extension-only
    /// types). The memberwise-Arbitrary strategy reads this.
    ///
    /// These are the parameters of the synthesized initializer, so a `let`
    /// that already has a value (`let version: Int = 1`) is left out: that
    /// initializer does not take it.
    public internal(set) var storedMembers: [StoredMember]
    /// `true` when the type's primary body contains any `init(...)`
    /// declaration. Swift suppresses the synthesized memberwise init in
    /// that case, so memberwise-Arbitrary derivation falls through to
    /// `.todo` — the synthesized init the strategy would call no longer
    /// exists. Inits declared in extensions don't suppress synthesis and
    /// don't set this flag.
    public let hasUserInit: Bool
    /// User-declared initializers captured from the type's primary body, in
    /// source order. Consumed by the Tier 6 `initializerBased` strategy when
    /// memberwise derivation can't apply. Empty when the scanner captured no
    /// init signatures (pre-Tier-6 callers, or a type with only the
    /// synthesized memberwise init).
    public let initializers: [InitializerSignature]
    /// How many of `initializers` the strategist passes over, from the first.
    /// `GeneratorResolver` sets it for a type whose first one leads back to the
    /// type itself without end, such as `init(copying: Self)`.
    var skippedInitializers = 0
    /// Enum cases (name + associated values) captured from the primary body,
    /// in source order. Consumed by the Tier 4 `enumCases` strategy. Empty
    /// for non-enums and pre-Tier-4 callers.
    public let enumCases: [EnumCase]
    /// Whether the scanner actually saw this type **declared**, as opposed to
    /// only extended.
    ///
    /// A whole-module scan reaches types it cannot see the declaration of —
    /// `extension Array: Foo` in this target, or a sibling module's type
    /// extended here. Everything member-shaped is then empty, and `kind`
    /// carries the `.struct` default rather than knowledge, so a diagnostic
    /// that reads those fields describes a declaration that was never in front
    /// of it. Defaults to `true` for the macro path, which is always attached
    /// to a declaration.
    public let hasPrimaryDeclaration: Bool
    /// Whose type it is. The scan sets it for a dependency's.
    package var home = TypeHome.target
    /// Whether the declaration has generic parameters. Its bare name then says
    /// nothing about them.
    package var isGeneric = false
    /// The type of `wrappedValue`, for a property wrapper.
    package var wrappedValueType: String?
    /// The module whose extension of the type has the `gen()`, if it is another
    /// one than the type's own.
    package var generatorModule: String?

    public init(
        name: String,
        kind: Kind,
        inheritedTypes: [String],
        hasUserGen: Bool,
        storedMembers: [StoredMember] = [],
        hasUserInit: Bool = false,
        initializers: [InitializerSignature] = [],
        enumCases: [EnumCase] = [],
        accessLevel: AccessLevel = .implicit,
        hasPrimaryDeclaration: Bool = true
    ) {
        self.hasPrimaryDeclaration = hasPrimaryDeclaration
        self.name = name
        self.kind = kind
        self.accessLevel = accessLevel
        self.inheritedTypes = inheritedTypes
        self.hasUserGen = hasUserGen
        self.storedMembers = storedMembers
        self.hasUserInit = hasUserInit
        self.initializers = initializers
        self.enumCases = enumCases
    }

    /// A class whose inheritance clause names `Sendable`, bare or `@unchecked` — the one kind of
    /// class a derived generator may produce, since `PropertyBackend.check` requires
    /// `Input: Sendable`. Matched as a whole type name, so `NotSendableMarker` does not count.
    /// Actors are excluded on purpose: calling into one needs `await`.
    public var isSendableClass: Bool {
        guard kind == .class else { return false }
        // Whitespace-split rather than trimmed: `PropertyLawCore` imports no Foundation, and the
        // spelling is `Sendable` or `@unchecked Sendable` with arbitrary spacing between words.
        return inheritedTypes.contains { (entry: String) -> Bool in
            let words = entry.split { $0 == " " || $0 == "\t" }.map(String.init)
            let bare = words.first == "@unchecked" ? Array(words.dropFirst()) : words
            return bare == ["Sendable"] || bare == ["Swift.Sendable"]
        }
    }
}
