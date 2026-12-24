import Foundation
import PropertyLawKit
import PropertyLawMinimalTypes

/// The codecs a feature can name, as the kit spells them.
enum LibraryCodec: String, CaseIterable {
    case json = ".json"
    case binaryPlist = ".binaryPlist"
    case minimal = ".minimal"
    /// Not one of the kit's: what a user writes for a server that sends ISO 8601 dates.
    case iso8601 = "JSON with ISO 8601 dates"

    func codec<Value: Codable & Sendable>(for _: Value.Type) -> CodableCodec<Value> {
        switch self {
        case .json:
            .json

        case .binaryPlist:
            .binaryPlist

        case .minimal:
            .minimal

        case .iso8601:
            CodableCodec(
                identifier: "JSON(iso8601)",
                encode: { value in
                    let encoder = JSONEncoder()
                    encoder.dateEncodingStrategy = .iso8601
                    return try encoder.encode(value)
                },
                decode: { data in
                    let decoder = JSONDecoder()
                    decoder.dateDecodingStrategy = .iso8601
                    return try decoder.decode(Value.self, from: data)
                }
            )
        }
    }
}
