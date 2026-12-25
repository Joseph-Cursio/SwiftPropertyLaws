import Foundation
import PropertyLawKit
import PropertyLawMinimalTypes
import Testing

/// The `.minimal` codec on values that hold values of their own type. Its bytes used to nest as
/// the value did, several levels for each of the value's own, and ran out of stack.
@Suite("Deep values under the minimal codec")
struct DeepValueTests {

    private struct Parcel: Codable, Equatable, Sendable {
        var label = "parcel"
        var parts: [Self] = []
        var spare: [String: Self] = [:]

        /// `depth` parcels, one inside the other.
        static func nested(_ depth: Int) -> Self {
            (0 ..< depth).reduce(Self()) { inner, level in
                Self(label: "level \(level)", parts: [Self(label: "beside"), inner])
            }
        }
    }

    /// How deeply the brackets in some JSON nest. No text in these values holds a bracket.
    private func nesting(of data: Data) -> Int {
        var depth = 0
        var deepest = 0
        for byte in data {
            switch byte {
            case UInt8(ascii: "["), UInt8(ascii: "{"):
                depth += 1
                deepest = max(deepest, depth)

            case UInt8(ascii: "]"), UInt8(ascii: "}"):
                depth -= 1

            default:
                break
            }
        }
        return deepest
    }

    /// The cause, checked where it can't crash the test run.
    @Test("the bytes nest no deeper for a deeper value")
    func bytesDoNotNest() throws {
        let codec = CodableCodec<Parcel>.minimal
        let shallow = try nesting(of: codec.encode(.nested(2)))
        #expect(try nesting(of: codec.encode(.nested(20))) == shallow)
    }

    /// Every shape a tree can have: empty and not, and items whose order shows.
    @Test("containers come back with what they held, in order")
    func containersKeepTheirContents() throws {
        let codec = CodableCodec<Parcel>.minimal
        let values = [
            Parcel(),
            Parcel(parts: [Parcel(label: "a"), Parcel(label: "b"), Parcel(label: "c")]),
            Parcel(parts: [Parcel()], spare: ["": Parcel(label: "no name"), "x": Parcel(parts: [Parcel()])]),
            .nested(3),
        ]
        for value in values {
            #expect(try codec.decode(codec.encode(value)) == value)
        }
        #expect(try CodableCodec<[Int]>.minimal.decode(CodableCodec<[Int]>.minimal.encode([])).isEmpty)
        #expect(try CodableCodec<Int>.minimal.decode(CodableCodec<Int>.minimal.encode(7)) == 7)
    }

    /// Each value is read as the type its container says, so that nothing but the damage is wrong
    /// with it. The first line of each group is sound.
    @Test("damaged bytes are an error, not a crash")
    func damagedBytes() throws {
        let one = #"{"leaf":{"_0":{"int":{"_0":1}}}}"#
        #expect(try decoded("[\(one)]", as: Int.self) == 1)
        #expect(throws: (any Error).self) { try decoded("[]", as: Int.self) }
        #expect(throws: (any Error).self) { try decoded("[\(one),\(one)]", as: Int.self) }

        #expect(try decoded(#"[{"array":{"count":1}},\#(one)]"#, as: [Int].self) == [1])
        for count in [-1, 0, 2, .max] {
            #expect(throws: (any Error).self, "count \(count)") {
                try decoded(#"[{"array":{"count":\#(count)}},\#(one)]"#, as: [Int].self)
            }
        }

        #expect(try decoded(#"[{"dictionary":{"keys":["a"]}},\#(one)]"#, as: [String: Int].self) == ["a": 1])
        #expect(throws: (any Error).self) {
            try decoded(#"[{"dictionary":{"keys":["a","b"]}},\#(one)]"#, as: [String: Int].self)
        }
    }

    private func decoded<T: Codable & Equatable & Sendable>(_ json: String, as _: T.Type) throws -> T {
        try CodableCodec<T>.minimal.decode(Data(json.utf8))
    }

    #if compiler(>=6.2) && os(macOS)
    /// In a process of its own, because a stack that runs out ends the process.
    @Test("a struct 100 levels deep comes back")
    func deepStructComesBack() async {
        await #expect(processExitsWith: .success) {
            await expectRoundTripOnTaskStack(Parcel.nested(100))
        }
    }

    private indirect enum CrateSlot: Codable, Equatable, Sendable {
        case empty
        case holds(Crate?)
    }

    private struct Crate: Codable, Equatable, Sendable {
        var slots: [CrateSlot] = []

        /// `depth` crates, one inside the other.
        static func nested(_ depth: Int) -> Self {
            (0 ..< depth).reduce(Self()) { inner, _ in Self(slots: [.holds(inner)]) }
        }
    }

    /// An enum puts more containers in each level, so it runs out sooner. This one stopped at 77
    /// when the encoder still turned its boxes into a tree by recursion.
    @Test("an enum 90 levels deep comes back")
    func deepEnumComesBack() async {
        await #expect(processExitsWith: .success) {
            await expectRoundTripOnTaskStack(Crate.nested(90))
        }
    }
    #endif
}

#if compiler(>=6.2) && os(macOS)
/// Stops the process unless `value` comes back from the `.minimal` codec. It runs on a thread with
/// the stack that Swift's tasks get, which is where a law check runs; the main thread's is larger.
private func expectRoundTripOnTaskStack<T: Codable & Equatable & Sendable>(_ value: T) async {
    await withCheckedContinuation { continuation in
        let thread = Thread {
            let codec = CodableCodec<T>.minimal
            let restored = try? codec.decode(codec.encode(value))
            precondition(restored == value, "the value came back changed")
            continuation.resume()
        }
        thread.stackSize = 512 * 1_024
        thread.start()
    }
}
#endif
