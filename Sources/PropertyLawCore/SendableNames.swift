/// Which names in an inheritance clause bring `Sendable`, and which are known
/// not to. Shared by the macros and the discovery plugin.
package enum SendableNames {

    /// The public protocols of `Swift` and `_Concurrency`, the two modules every
    /// file imports implicitly, that refine `Sendable`, directly or through one
    /// another. Read from the macOS 27.0 SDK's `.swiftinterface` files as a
    /// fixed point over all 112 protocol declarations in them, not written from
    /// memory. `SerialExecutor` and `TaskExecutor` reach `Sendable` through
    /// `Executor`. `UnsafeSendable` is deprecated but still public.
    /// `SendableMetatype` is not here: `Sendable` refines it, not the reverse.
    package static let standardLibraryRefinements: Set<String> = [
        "Actor", "Clock", "CodingKey", "DurationProtocol", "Error", "Executor",
        "InstantProtocol", "SerialExecutor", "TaskExecutor", "UnsafeSendable",
    ]

    /// Foundation's public protocols that refine `Sendable`, read the same way
    /// from its `.swiftinterface` (40 protocol declarations, closed over the
    /// standard library's). Foundation ships no sources, so the discovery
    /// plugin's context files cannot supply these, and `struct AppError:
    /// LocalizedError` is common in exactly the code the plugin scans. The
    /// first three reach `Sendable` through `Error`. `AsyncMessage` is nested
    /// in `NotificationCenter` and seeded under the name a conformance spells.
    /// Other SDK frameworks are left out: SwiftUI's and Distributed's
    /// refinements are adopted by views, documents and distributed actors,
    /// which have no laws to check, and an actor is `Sendable` already.
    package static let foundationRefinements: Set<String> = [
        "CustomNSError", "LocalizedError", "RecoverableError",
        "AttributedStringProtocol", "NotificationCenter.AsyncMessage",
        "SortComparator", "StandardPredicateExpression",
    ]

    /// Names in an inheritance clause that are known not to bring `Sendable`.
    /// Any other name may, as with `KnownProtocol.namesWithoutEquatable`. That
    /// list is used here too, less the names that do refine `Sendable`. Delegate
    /// protocols aren't added: `URLSessionDelegate` does.
    package static let namesWithoutSendable: Set<String> = KnownProtocol.namesWithoutEquatable
        .union(KnownProtocol.allCases.map(\.declarationName))
        .union([
            "NSCoding", "NSCopying", "NSMutableCopying", "NSObject", "NSObjectProtocol", "NSSecureCoding", "OptionSet",
            "ActionIdempotenceInvariant", "BiconditionalInvariant", "CardinalityInvariant", "ConservationInvariant",
            "DefensiveCopy", "InteractionInvariant", "ReferentialIntegrityInvariant", "StableIdentity",
            "ValueSemantic",
        ])
        .subtracting(standardLibraryRefinements)
        .subtracting(foundationRefinements)
        .subtracting(["Sendable"])

    /// Whether `name`, as an inheritance clause writes it, is known not to bring
    /// `Sendable`.
    package static func isKnownToLackSendable(_ name: String) -> Bool {
        KnownProtocol.isKnown(name, in: namesWithoutSendable)
    }
}
