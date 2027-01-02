@testable import PropertyLawMacroImpl
import SwiftDiagnostics
import SwiftIfConfig
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import Testing

/// Every check needs a `Sendable` type, and Swift doesn't work that out for a
/// class. A macro writes the test and warns, since an extension it can't see
/// may add the conformance (issue #247).
struct SendableWarningTests {

    /// How a macro's target is built.
    private enum Target {
        case swift6, swift5
        /// With `.defaultIsolation(MainActor.self)`, or with the feature alone.
        case onMainActor
        /// By a compiler before Swift 6.3, which doesn't say.
        case unknown

        var configuration: StaticBuildConfiguration? {
            guard self != .unknown else { return nil }
            return StaticBuildConfiguration(
                features: self == .onMainActor ? ["InferIsolatedConformances"] : [],
                languageVersion: self == .swift5 ? VersionTuple(5, 10) : VersionTuple(6),
                compilerVersion: VersionTuple(6, 4)
            )
        }
    }

    private static let message = "Buffer is a class that doesn't declare Sendable, which every check needs. "
        + "The test compiles only if an extension or a protocol of your own adds it. "
        + "To silence this, declare Sendable here and nowhere else, "
        + "or @unchecked Sendable if the compiler doesn't accept that."

    private static let macros: [String: any PeerMacro.Type] = [
        "PropertyLawSuite": PropertyLawSuiteMacro.self,
        "InteractionInvariantTests": InteractionInvariantTestsMacro.self,
        "ValueSemanticTests": ValueSemanticTestsMacro.self,
        "DefensiveCopyTests": DefensiveCopyTestsMacro.self,
        "StableIdentityTests": StableIdentityTestsMacro.self,
    ]

    @Test(arguments: [
        ("PropertyLawSuite", "Equatable"), ("InteractionInvariantTests", "CardinalityInvariant"),
        ("ValueSemanticTests", "ValueSemantic"), ("DefensiveCopyTests", "DefensiveCopy"),
        ("StableIdentityTests", "StableIdentity"),
    ])
    func everyMacroWarnsAndWritesTheTest(macro: String, conformance: String) throws {
        let declaration = "final class Buffer: \(conformance) { static func gen() {} }"
        let (code, said) = try expand(macro, on: declaration, in: .swift6)
        #expect(said.map(\.message) == [Self.message])
        #expect(said.map(\.severity) == [.warning])
        #expect(said.map(\.diagnosticID) == [MessageID(domain: "PropertyLawMacro", id: "notSendable")])
        #expect(code.contains("check\(conformance == "CardinalityInvariant" ? "InteractionInvariant" : conformance)"))
    }

    @Test(arguments: [
        "class Buffer: DefensiveCopy, Codable, Identifiable", "public final class Buffer: DefensiveCopy",
        "class Buffer: NSObject, DefensiveCopy", "class Buffer: DefensiveCopy, Swift.Hashable",
        "@objc class Buffer: DefensiveCopy", "@Observable class Buffer: DefensiveCopy",
        "class Buffer: DefensiveCopy, ObservableObject", "class Buffer: DefensiveCopy, ~Copyable",
        "@_spi(Kit) class Buffer: DefensiveCopy", "nonisolated class Buffer: DefensiveCopy",
    ])
    func whatSaysNothingAboutSendableDoesNotSilenceIt(declaration: String) throws {
        #expect(try warnings(on: declaration) == [Self.message])
    }

    /// Without one of these names in the list, a class that has it would get no
    /// warning, and nothing else would show it.
    @Test(arguments: [
        "NSCoding", "NSCopying", "NSMutableCopying", "NSObject", "NSObjectProtocol", "NSSecureCoding", "OptionSet",
        "ActionIdempotenceInvariant", "BiconditionalInvariant", "CardinalityInvariant", "ConservationInvariant",
        "InteractionInvariant", "ReferentialIntegrityInvariant", "StableIdentity", "ValueSemantic",
    ])
    func aNameInTheListDoesNotSilenceIt(name: String) throws {
        #expect(try warnings(on: "class Buffer: DefensiveCopy, \(name)") == [Self.message])
    }

    /// `Entity` may refine `Sendable`, `Base` may be on the main actor, and
    /// `@Store` may be a global actor.
    @Test(arguments: [
        "final class Buffer: DefensiveCopy, Sendable", "class Buffer: DefensiveCopy, @unchecked Sendable",
        "class Buffer: @unchecked Swift.Sendable, DefensiveCopy", "class Buffer: DefensiveCopy, Entity",
        "class Buffer: Base, DefensiveCopy", "class Buffer: Base<Int>, DefensiveCopy",
        "class Buffer: DefensiveCopy, Error", "class Buffer: DefensiveCopy, LocalizedError",
        "class Buffer: DefensiveCopy, Kit.Identifiable", "@MainActor class Buffer: DefensiveCopy",
        "@Swift.MainActor class Buffer: DefensiveCopy", "@_Concurrency.MainActor class Buffer: DefensiveCopy",
        "@Store class Buffer: DefensiveCopy", "@_Store class Buffer: DefensiveCopy",
        "#if DEBUG\n@MainActor\n#endif\nclass Buffer: DefensiveCopy",
    ])
    func aClassThatMayBeSendableIsNotWarnedAbout(declaration: String) throws {
        #expect(try warnings(on: declaration).isEmpty)
    }

    /// Swift works it out for these, or they are `Sendable` whatever they say.
    @Test(arguments: [
        "struct Buffer: DefensiveCopy", "enum Buffer: DefensiveCopy", "actor Buffer: DefensiveCopy",
    ])
    func onlyAClassIsWarnedAbout(declaration: String) throws {
        #expect(try warnings(on: declaration).isEmpty)
    }

    /// There the test compiles, or nobody knows.
    @Test func aBuildThatMayWorkIsNotWarnedAbout() throws {
        let declaration = "class Buffer: DefensiveCopy"
        #expect(try warnings(on: declaration, in: .swift5).isEmpty)
        #expect(try warnings(on: declaration, in: .onMainActor).isEmpty)
        #expect(try warnings(on: declaration, in: .unknown).isEmpty)
    }

    /// Wherever the target puts its classes, this one is on no actor.
    @Test func aNonisolatedClassIsWarnedAboutInAnyTarget() throws {
        let declaration = "nonisolated final class Buffer: DefensiveCopy"
        #expect(try warnings(on: declaration, in: .onMainActor) == [Self.message])
        #expect(try warnings(on: declaration, in: .swift5).isEmpty)
    }

    /// For such a class Swift itself only warns, so the test compiles. With
    /// warnings as errors, the macro's would be the one that stops the build.
    @Test(arguments: ["@preconcurrency", "@preconcurrency nonisolated"])
    func aPreconcurrencyClassIsNotWarnedAbout(attribute: String) throws {
        #expect(try warnings(on: "\(attribute) class Buffer: DefensiveCopy").isEmpty)
    }

    /// Both, or the author would meet them one after the other.
    @Test func aClassThatIsNotEquatableEitherGetsBothWarnings() throws {
        let declaration = "class Buffer: Codable { static func gen() {} }"
        let said = try expand("PropertyLawSuite", on: declaration, in: .swift6).said
        #expect(said.map(\.diagnosticID) == ["notEquatable", "notSendable"].map {
            MessageID(domain: "PropertyLawMacro", id: $0)
        })
    }

    /// The reason why it has no generator names `Sendable` already.
    @Test func aClassWithoutAGeneratorIsWarnedAboutOnce() throws {
        let said = try expand("PropertyLawSuite", on: "class Buffer: Equatable {}", in: .swift6).said
        let reason = try #require(said.first?.message)
        #expect(said.count == 1)
        #expect(reason.contains("the class is not `Sendable`"))
    }

    /// No test is written for a generic type, so none fails to compile.
    @Test(arguments: [
        ("DefensiveCopyTests", "DefensiveCopy"), ("InteractionInvariantTests", "CardinalityInvariant"),
        ("PropertyLawSuite", "Equatable"),
    ])
    func aGenericClassIsOnlyToldThatItIsGeneric(macro: String, conformance: String) throws {
        let said = try expand(macro, on: "class Buffer<Item>: \(conformance) {}", in: .swift6).said
        #expect(said.map(\.message) == [PropertyLawDiagnostic.genericType(typeName: "Buffer", open: "Buffer").message])
    }

    /// Nor is one for a class that has nothing to check.
    @Test(arguments: ["DefensiveCopyTests", "InteractionInvariantTests", "PropertyLawSuite"])
    func aClassWithoutTheProtocolIsOnlyToldThat(macro: String) throws {
        let (code, said) = try expand(macro, on: "class Buffer {}", in: .swift6)
        #expect(code.isEmpty)
        #expect(said.count == 1)
        #expect(said.allSatisfy { $0.diagnosticID != MessageID(domain: "PropertyLawMacro", id: "notSendable") })
    }

    private func warnings(
        on declaration: String,
        in target: Target = .swift6
    ) throws -> [String] {
        try expand("DefensiveCopyTests", on: "\(declaration) {}", in: target).said.map(\.message)
    }

    /// What a macro writes beside one declaration, and what it says about it.
    private func expand(
        _ macro: String,
        on declaration: String,
        in target: Target
    ) throws -> (code: String, said: [any DiagnosticMessage]) {
        let context = BasicMacroExpansionContext(buildConfiguration: target.configuration)
        let type = try #require(Parser.parse(source: declaration).statements.first?.item.as(DeclSyntax.self))
        let implementation = try #require(Self.macros[macro])
        let written = try implementation.expansion(of: "@\(raw: macro)", providingPeersOf: type, in: context)
        return (written.map(\.description).joined(), context.diagnostics.map(\.diagMessage))
    }
}
