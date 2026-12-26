@testable import PropertyLawMinimalTypes
import Testing

/// Encoding a long array or a large dictionary takes time in line with its length. Each write used
/// to copy everything written before it, so 40,000 numbers took seconds.
///
/// The tests count copies instead of measuring time. A container that grows in place moves to new
/// storage only when it runs out of room, and it doubles its room, so 1,000 writes move it about
/// ten times. One that is copied moves with every write.
@Suite("Wide containers under the minimal encoder")
struct WideContainerTests {

    private static let writes = 1_000
    private static let movesAllowed = 30

    /// The address of what an array or a dictionary keeps its elements in.
    private func storage(of box: EncodedBox) -> UInt {
        switch box.content {
        case let .array(items): unsafeBitCast(items, to: UInt.self)
        case let .dictionary(entries): unsafeBitCast(entries, to: UInt.self)
        case .unwritten, .value: 0
        }
    }

    /// How often the storage of `box` moves while `write` is called for each of the writes.
    private func moves(of box: EncodedBox, write: (Int) throws -> Void) rethrows -> Int {
        var moves = 0
        var last = storage(of: box)
        for index in 0 ..< Self.writes {
            try write(index)
            let current = storage(of: box)
            if current != last { moves += 1 }
            last = current
        }
        return moves
    }

    private struct NumberKey: CodingKey {
        let intValue: Int?
        var stringValue: String { "\(intValue ?? 0)" }

        init(_ number: Int) { intValue = number }
        init?(intValue: Int) { self.init(intValue) }
        init?(stringValue _: String) { nil }
    }

    @Test("an array is not copied for each item")
    func arrayGrowsInPlace() throws {
        let encoder = BoxedEncoder(codingPath: [], refusals: RefusalRecord())
        var container = encoder.unkeyedContainer()
        #expect(try moves(of: encoder.box) { try container.encode($0) } <= Self.movesAllowed)
        #expect(container.count == Self.writes)
    }

    @Test("an array is not copied for each nested container")
    func arrayOfContainersGrowsInPlace() {
        let encoder = BoxedEncoder(codingPath: [], refusals: RefusalRecord())
        var container = encoder.unkeyedContainer()
        #expect(moves(of: encoder.box) { _ in _ = container.nestedUnkeyedContainer() } <= Self.movesAllowed)
        #expect(container.count == Self.writes)
    }

    @Test("a dictionary is not copied for each value")
    func dictionaryGrowsInPlace() throws {
        let encoder = BoxedEncoder(codingPath: [], refusals: RefusalRecord())
        var container = encoder.container(keyedBy: NumberKey.self)
        #expect(try moves(of: encoder.box) { try container.encode($0, forKey: NumberKey($0)) } <= Self.movesAllowed)
    }

    @Test("a dictionary is not copied for each nested container")
    func dictionaryOfContainersGrowsInPlace() {
        let encoder = BoxedEncoder(codingPath: [], refusals: RefusalRecord())
        var container = encoder.container(keyedBy: NumberKey.self)
        #expect(moves(of: encoder.box) { index in
            _ = container.nestedUnkeyedContainer(forKey: NumberKey(index))
        } <= Self.movesAllowed)
    }
}
