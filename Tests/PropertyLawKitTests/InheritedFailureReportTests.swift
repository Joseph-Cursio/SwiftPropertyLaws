@testable import PropertyLawKit
import Testing

/// An inherited law's failure is reported once, as the caller's enforcement says
/// (issue #164).
@Suite("One report per inherited failure")
struct InheritedFailureReportTests {

    /// Its iterator starts again after returning `nil`, which breaks
    /// `IteratorProtocol.terminationStability` (Conventional) and nothing else.
    private struct Rota: RandomAccessCollection {
        let days: Int

        var startIndex: Int { 0 }
        var endIndex: Int { days }

        subscript(position: Int) -> Int { position }

        func makeIterator() -> Turns { Turns(days: days) }
    }

    private struct Turns: IteratorProtocol {
        let days: Int
        var turn = -1

        mutating func next() -> Int? {
            turn = turn == days ? 0 : turn + 1
            return turn == days ? nil : turn
        }
    }

    /// Four checks inherit the law here, and each used to report it again.
    @Test("a law inherited through four checks is warned about once")
    func aDeeplyInheritedFailureWarnsOnce() async throws {
        var results: [CheckResult] = []
        let warnings = try await recordedWarnings {
            results = try await checkRandomAccessCollectionPropertyLaws(
                using: Gen.always(Rota(days: 3)), options: LawCheckOptions(budget: .custom(trials: 3))
            )
        }
        #expect(lawsReported(in: warnings) == ["IteratorProtocol.terminationStability"])
        #expect(results.filter(\.isViolation).map(\.protocolLaw) == ["IteratorProtocol.terminationStability"])
    }

    /// The error carries only what throws, and the rest is still warned about.
    @Test("a Conventional failure beside an inherited Strict one is warned about once")
    func aWarningBesideAnInheritedStrictFailure() async throws {
        var thrown: [String] = []
        let warnings = try await recordedWarnings {
            do {
                try await checkStrideablePropertyLaws(
                    using: Gen<Int>.int(in: 1 ... 5).map(Ticket.init),
                    strideGenerator: Gen<Int>.int(in: 1 ... 5)
                )
            } catch let violation as PropertyLawViolation {
                thrown = violation.results.map(\.protocolLaw)
            }
        }
        #expect(thrown == ["Comparable.irreflexivity", "Comparable.operatorConsistency"])
        #expect(lawsReported(in: warnings) == ["Comparable.totality"])
    }

    /// The inherited Conventional failure was left out, and warned about instead.
    @Test("a strict check throws an inherited Conventional failure with the Strict ones")
    func aStrictCheckNamesInheritedFailures() async throws {
        var thrown: [String] = []
        let warnings = try await recordedWarnings {
            do {
                try await checkStrideablePropertyLaws(
                    using: Gen<Int>.int(in: 1 ... 5).map(Ticket.init),
                    strideGenerator: Gen<Int>.int(in: 1 ... 5),
                    options: LawCheckOptions(enforcement: .strict)
                )
            } catch let violation as PropertyLawViolation {
                thrown = violation.results.map(\.protocolLaw)
            }
        }
        #expect(Set(thrown) == ["Comparable.irreflexivity", "Comparable.operatorConsistency", "Comparable.totality"])
        #expect(warnings.isEmpty)
    }

    /// Its `<` is written as `<=`.
    private struct Ticket: Strideable {
        let number: Int

        static func < (left: Self, right: Self) -> Bool { left.number <= right.number }

        func distance(to other: Self) -> Int { other.number - number }
        func advanced(by steps: Int) -> Self { Self(number: number + steps) }
    }
}
