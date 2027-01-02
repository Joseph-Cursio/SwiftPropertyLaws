import PropertyLawCore
import SwiftSyntax

/// Which protocols in the scanned module (transitively) refine `Sendable`.
///
/// **Measured 2026-08-08 on swift-syntax, and it invalidated the first version
/// of the `Sendable` skip rule.** That rule looked for the literal string
/// `Sendable` in a type's own inheritance clause, and documented its own
/// blind spot: *"a type made Sendable by … an inherited protocol that itself
/// refines Sendable"*. `SwiftSyntax` is exactly that shape —
/// `public protocol SyntaxProtocol: …, Sendable` with every node declared
/// `public struct AccessorBlockSyntax: SyntaxProtocol, SyntaxHashable` — so the
/// rule skipped **673 types in one module**, every one of them a false
/// positive. A documented limitation at that scale is not a limitation, it is
/// the rule not working.
///
/// The fix is a fixed point over the module's own protocol declarations:
/// `Sendable` seeds the set, and any protocol inheriting something already in
/// it joins. Two passes would miss a three-deep chain, so it iterates to
/// convergence.
///
/// **The standard library's refinements seed it too.** Seeding with `Sendable`
/// alone treated a type whose only route to it is `Error` as not `Sendable`.
/// Measured 2026-10-29 by rescanning the PRD §8 Pass 1 packages: **11 of the 44
/// types skipped as "`public` without `Sendable`" were Sendable after all**:
/// `ArgumentParser.ExitCode: Error, RawRepresentable, Hashable` and seven other
/// error types, a `Clock` and its `InstantProtocol` instant, and an actor. A
/// module cannot redeclare the standard library, so that part of the "other
/// module" blind spot is a fixed list rather than a limit of syntax. Foundation
/// is seeded the same way, because it ships no sources either.
///
/// **A third-party protocol is seen when its source is.** The discovery plugin
/// passes every SwiftPM dependency's sources as context files, and they are
/// parsed here with the target's. Measured on the same packages with their
/// dependencies as context: Hummingbird's `Application`, `Sendable` through
/// swift-service-lifecycle's `Service`, stops being skipped, and every skip
/// left is a type that really is not `Sendable`. What stays invisible is a
/// module with no sources, an SDK framework other than Foundation or a binary
/// target, so a type conforming only to one of its protocols remains a false
/// positive.
enum SendableProtocols {

    /// Names of protocols that refine `Sendable`, including `Sendable` itself
    /// and its `@unchecked` spelling.
    static func refining(in files: [SourceFileSyntax]) -> Set<String> {
        var inherits: [String: [String]] = [:]
        for file in files {
            collect(from: file.statements.map(\.item), into: &inherits)
        }
        // A module's own protocol shadows a standard-library one of the same
        // name, so a seed the module redeclares is judged by the module's
        // inheritance clause instead, like any other protocol it declares.
        var sendable = SendableNames.standardLibraryRefinements
            .union(SendableNames.foundationRefinements)
            .subtracting(inherits.keys)
            .union(["Sendable"])
        var changed = true
        while changed {
            changed = false
            for (name, parents) in inherits where !sendable.contains(name) {
                if parents.contains(where: { sendable.contains(normalized($0)) }) {
                    sendable.insert(name)
                    changed = true
                }
            }
        }
        return sendable
    }

    /// Whether any of `inheritedNames` supplies `Sendable`, given the module's
    /// refining set. Matches the bare and `@unchecked` spellings directly so a
    /// caller needs no special case for either.
    static func satisfiesSendable(
        inheritedNames: [String],
        refining: Set<String>
    ) -> Bool {
        inheritedNames.contains { refining.contains(normalized($0)) }
    }

    /// `@unchecked Sendable`, `any Sendable` and `Swift.Sendable` reduce to
    /// `Sendable`; generic arguments and whitespace are dropped so `Foo<Bar>`
    /// compares as `Foo`. Only the seeded modules' qualifiers are stripped:
    /// Hummingbird spells one conformance `Swift.Error` because it declares a
    /// type named `Error` of its own.
    static func normalized(_ name: String) -> String {
        var text = name
        for prefix in ["@unchecked ", "@retroactive ", "any ", "some ", "Swift.", "_Concurrency.", "Foundation."] {
            while text.hasPrefix(prefix) { text.removeFirst(prefix.count) }
        }
        if let angle = text.firstIndex(of: "<") { text = String(text[text.startIndex ..< angle]) }
        return text.trimmingCharacters(in: [" "])
    }

    /// Protocol declarations at any nesting depth — a protocol nested in a type
    /// is unusual but costs nothing to walk, and missing one would silently
    /// reintroduce the false positives this exists to remove.
    private static func collect(
        from items: [CodeBlockItemSyntax.Item],
        into inherits: inout [String: [String]]
    ) {
        for item in items {
            if let proto = item.as(ProtocolDeclSyntax.self) {
                inherits[proto.name.text] = (proto.inheritanceClause?.inheritedTypes ?? [])
                    .map(\.type.trimmedDescription)
                collect(from: members(of: proto.memberBlock), into: &inherits)
                continue
            }
            guard let group = item.as(DeclSyntax.self)?.asProtocol(DeclGroupSyntax.self) else {
                continue
            }
            collect(from: members(of: group.memberBlock), into: &inherits)
        }
    }

    private static func members(of block: MemberBlockSyntax) -> [CodeBlockItemSyntax.Item] {
        block.members.compactMap { CodeBlockItemSyntax.Item($0.decl) }
    }
}
