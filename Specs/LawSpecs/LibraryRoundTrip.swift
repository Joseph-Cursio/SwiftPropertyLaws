import Gherkin
import PropertyLawKit

/// The `Codable` round trip of one type a feature shows, on its `samples`.
struct LibraryRoundTrip: Sendable {
    typealias Check = @Sendable (LawCheckOptions) async throws -> [CheckResult]

    let typeName: String
    /// Makes the check of a codec and a mode, or fails if the type has no such field or comparison.
    let prepare: @Sendable (LibraryCodec, LibraryMode) throws -> Check

    /// `fields` are the type's, by name, for `.partial(fields:)`. `isSame` is its own comparison, if it has one, for
    /// `.semantic(equivalent:)`.
    init<Value: Codable & Equatable & Sampled>(
        _: Value.Type,
        fields: [String: PartialKeyPath<Value> & Sendable] = [:],
        isSame: (@Sendable (Value, Value) -> Bool)? = nil
    ) {
        typeName = String(describing: Value.self)
        prepare = { codec, mode in
            let config = CodableLawConfig(
                mode: try Self.mode(mode, fields: fields, isSame: isSame),
                codec: codec.codec(for: Value.self)
            )
            return { try await checkCodablePropertyLaws(using: Value.drawn, config: config, options: $0) }
        }
    }

    private static func mode<Value: Sendable>(
        _ mode: LibraryMode,
        fields: [String: PartialKeyPath<Value> & Sendable],
        isSame: (@Sendable (Value, Value) -> Bool)?
    ) throws -> CodableRoundTripMode<Value> {
        switch mode {
        case .strict:
            return .strict

        case .semantic:
            guard let isSame else {
                throw StepFailure("\(Value.self) has no isSame.")
            }
            return .semantic(equivalent: isSame)

        case let .partial(names):
            return .partial(fields: try names.map { name in
                guard let field = fields[name] else {
                    let known = LawSteps.list(fields.keys.sorted())
                    throw StepFailure("\(Value.self) has no field \(name) here. It has: \(known).")
                }
                return field
            })
        }
    }

    /// The round trip of the type called `typeName`.
    static func named(_ typeName: String) throws -> Self {
        guard let roundTrip = KitFixtures.roundTrips.first(where: { $0.typeName == typeName }) else {
            throw StepFailure("\(typeName) has no Codable round trip here.")
        }
        return roundTrip
    }
}
