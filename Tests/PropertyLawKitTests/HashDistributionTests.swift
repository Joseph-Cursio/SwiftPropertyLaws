import PropertyBased
@testable import PropertyLawKit
import Testing

private struct EqualWithOtherHash: Hashable, Sendable {
    let value: Int

    static func == (_: Self, _: Self) -> Bool { true }

    func hash(into hasher: inout Hasher) {
        hasher.combine(value)
    }
}

private final class ComparisonCounter {
    var count = 0
}

private struct CountedComparison: Hashable {
    let value: Int
    let hash: Int
    let counter: ComparisonCounter

    static func == (left: Self, right: Self) -> Bool {
        left.counter.count += 1
        return left.value == right.value
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(hash)
    }
}

/// `Hashable.distribution` compared the number of hashes with the number of
/// trials, so it reported any type with few values (issue #179).
struct HashDistributionTests {
    private static let budgets: [TrialBudget] = [.sanity, .standard, .thorough]

    private func distribution<Value: Hashable & Sendable>(
        of generator: Generator<Value, some SendableSequenceType>,
        budget: TrialBudget = .standard
    ) async throws -> CheckResult {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            results = try await checkHashablePropertyLaws(
                using: generator,
                options: LawCheckOptions(
                    budget: budget,
                    seed: Seed(stateA: 0x9E37_79B9, stateB: 0x7F4A_7C15, stateC: 0xBF58_476D, stateD: 0x94D0_49BB)
                ),
                laws: .ownOnly
            )
        }
        return try #require(results.first { $0.protocolLaw == "Hashable.distribution" })
    }

    @Test("a type with few values passes at every budget", arguments: budgets)
    func fewValues(_ budget: TrialBudget) async throws {
        #expect(try await distribution(of: Gen<Bool>.bool(), budget: budget).outcome == .passed)
        let numbers = Gen<Int>.int(in: 1 ... 9)
        #expect(try await distribution(of: numbers, budget: budget).outcome == .passed)
    }

    @Test("a hash that is always the same is reported at every budget", arguments: budgets)
    func constantHash(_ budget: TrialBudget) async throws {
        let values = Gen<Int>.int(in: 0 ... 1_000).map { DegenerateHasher(value: $0) }
        let result = try await distribution(of: values, budget: budget)
        let expected = "\(budget.trialCount) samples produced only 1 unique hashValues, and at least "
        let text = result.counterexample ?? "passed"
        #expect(text.hasPrefix(expected), "\(text)")
        #expect(text.contains(" different values share one; last sample: DH("), "\(text)")
    }

    @Test("ten values may share a hash, and eleven may not")
    func theThreshold() async throws {
        let ten = Gen<Int>.int(in: 1 ... 10).map { DegenerateHasher(value: $0) }
        #expect(try await distribution(of: ten).outcome == .passed)
        let eleven = Gen<Int>.int(in: 1 ... 11).map { DegenerateHasher(value: $0) }
        #expect(try await distribution(of: eleven).isViolation)
    }

    @Test("values that aren't equal to themselves aren't counted as different ones")
    func notEqualToThemselves() async throws {
        let readings = Gen<Int>.int(in: 0 ... 20).map { $0 == 0 ? 1.5 : Double.nan }
        #expect(try await distribution(of: readings).outcome == .passed)
    }

    /// A `Set` of these values would stop the process: they are all equal, and
    /// their hashes differ.
    @Test("a type whose == and hash disagree doesn't stop the check")
    func equalButDifferentHash() async throws {
        let values = Gen<Int>.int(in: 0 ... 30).map { EqualWithOtherHash(value: $0) }
        var spread = HashSpread<EqualWithOtherHash>(draws: 1_000)
        for value in 0 ..< 1_000 { spread.record(EqualWithOtherHash(value: value % 31)) }
        #expect(spread.crowding() == nil)
        await #expect(throws: PropertyLawViolation.self) { _ = try await distribution(of: values) }
    }

    /// Most values share one hash, and the rest have good ones. The good ones
    /// must not raise the number of comparisons for the others.
    @Test("a poor hash costs at most a hundred comparisons for each draw")
    func fewComparisons() {
        let counter = ComparisonCounter()
        let draws = 5_000
        var spread = HashSpread<CountedComparison>(draws: draws)
        for value in 0 ..< draws {
            spread.record(CountedComparison(value: value, hash: value < 450 ? value : 450, counter: counter))
        }
        let crowding = spread.crowding()
        #expect(crowding?.hashes == 451)
        #expect(crowding?.sharingOne == 100)
        #expect(counter.count < 101 * draws, "\(counter.count) comparisons")
    }

    /// Two hashes for a thousand draws, and only one more value than they may
    /// carry: the values of every hash count, and repeated ones count once.
    @Test("the values of all hashes are added up", arguments: [(10, false), (11, true)])
    func valuesOfEveryHash(_ valuesOfSecond: Int, _ isReported: Bool) {
        let counter = ComparisonCounter()
        var spread = HashSpread<CountedComparison>(draws: 1_000)
        for draw in 0 ..< 1_000 {
            let hash = draw % 2
            let value = hash == 0 ? draw / 2 % 10 : 100 + draw / 2 % valuesOfSecond
            spread.record(CountedComparison(value: value, hash: hash, counter: counter))
        }
        #expect((spread.crowding() != nil) == isReported)
    }
}
