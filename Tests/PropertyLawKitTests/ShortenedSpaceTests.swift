import PropertyLawKit
import Testing

/// A space built from one that `prefix` shortened still knows what it left out
/// (issue #171).
@Suite("A space built from a shortened one")
struct ShortenedSpaceTests {
    private static let moves = Every.elements("move", in: ["add", "remove", "undo"])

    @Test("sequences over a shortened list aren't the whole space", arguments: [
        // kept moves, longest sequence, sequences kept, sequences in all
        (2, 2, 7, 13), (1, 3, 4, 40), (0, 2, 1, 13), (2, 0, 1, 1), (3, 2, 13, 13),
    ])
    func sequencesRememberTheFullSpace(kept: Int, longest: Int, count: Int, fullCount: Int) {
        let space = Every.sequences("moves", of: Self.moves.prefix(kept), upTo: longest)
        #expect(space.count == count)
        #expect(space.fullCount == fullCount)
        #expect(space.isComplete == (count == fullCount))
    }

    @Test("the walk over them reports what it left out")
    func theWalkReportsPartialCoverage() async throws {
        let space = Every.sequences("moves", of: Self.moves.prefix(2), upTo: 2)
        let results = try await checkEveryCase(of: space, law: "Spike.law") { $0.count < 3 }
        #expect(results.map(\.coverage) == [SpaceCoverage(casesRun: 7, spaceSize: 13)])
    }

    /// A million items make 10^24 sequences of four, too many for an `Int`.
    @Test("a full size that doesn't fit in an Int is Int.max, and doesn't trap")
    func aHugeFullSpaceStillWorks() {
        let few = Every.elements("item", in: 0 ..< 1_000_000).prefix(2)
        let space = Every.sequences("items", of: few, upTo: 4)
        #expect(space.count == 31)
        #expect(space.fullCount == Int.max)
        #expect(!space.isComplete)

        let pairs = Every.product(space, Self.moves)
        #expect(pairs.count == 93)
        #expect(pairs.fullCount == Int.max)
        #expect(!pairs.isComplete)
    }

    @Test("the report doesn't give Int.max as the exact size")
    func theReportSaysAtLeast() async throws {
        let few = Every.elements("item", in: 0 ..< 1_000_000).prefix(2)
        let space = Every.sequences("items", of: few, upTo: 4)
        let options = LawCheckOptions(seed: Seed(stateA: 1, stateB: 2, stateC: 3, stateD: 4))
        do {
            try await checkEveryCase(of: space, law: "Spike.law") { $0.count < 3 }
            Issue.record("the law should fail")
        } catch let violation as PropertyLawViolation {
            #expect("\(violation)".contains("[Strict, failed at case 8 of at least \(Int.max)]"), "\(violation)")
        }
        let drawn = try await checkSampledCases(of: space, law: "Spike.law", options: options) { $0.count < 5 }
        #expect(drawn.map(\.coverage) == [nil], "too large a space has no size to report")
    }

    @Test("a product with a factor cut to nothing isn't complete")
    func anEmptiedFactorIsNotTheWholeSpace() {
        let none = Self.moves.prefix(0)
        for space in [Every.product(none, Self.moves), Every.product(Self.moves, none)] {
            #expect(space.isEmpty)
            #expect(space.fullCount == 9)
            #expect(!space.isComplete)
        }
        let empty = Every.elements("nothing", in: [String]())
        #expect(Every.product(empty, Self.moves).isComplete, "no pairs exist, and none were left out")
    }
}
