import Foundation
import PropertyBased
@testable import PropertyLawKit
import Testing

/// **The conditional laws, and the antecedent that a realistic generator does
/// not reach.**
///
/// `Equatable.transitivity` says nothing until three drawn values satisfy
/// `x == y && y == z`. `Hashable.equalityConsistency` says nothing until two
/// satisfy `x == y`. Neither counts how often that happened, so a run that never
/// reached the case reports a pass it has not earned — silently, with no
/// diagnostic anywhere.
@Suite("Rare antecedents in the conditional equality laws")
struct RareAntecedentTests {

    /// `==` is "within 1", which is reflexive and symmetric and **not
    /// transitive**: `0 == 1` and `1 == 2`, but `0 != 2`. A real bug shape, and
    /// the kit's own planted-bug suite drives it with a hand-narrowed `0...3`.
    struct Rounding: Equatable, Sendable, CustomStringConvertible {
        let raw: Int

        static func == (lhs: Self, rhs: Self) -> Bool { abs(lhs.raw - rhs.raw) <= 1 }

        var description: String { "R(\(raw))" }
    }

    private func carrier(upTo bound: Int) -> Enumeration<Rounding> {
        Every.elements("r", in: (0 ... bound).map { Rounding(raw: $0) })
    }

    private func sampledCatchesViolation(bound: Int, seed: UInt64) async -> Bool {
        let generator = Gen<Int>.int(in: 0 ... bound).map { Rounding(raw: $0) }
        do {
            _ = try await checkEquatablePropertyLaws(
                using: generator,
                options: LawCheckOptions(
                    budget: .standard,
                    seed: Seed(stateA: seed &+ 1, stateB: 2, stateC: 3, stateD: 4)
                )
            )
            return false
        } catch {
            return true
        }
    }

    /// **The measurement this whole entry point exists for.** A genuinely
    /// non-transitive `==` is caught reliably from a narrow domain and not at all
    /// from an ordinary one — and `0...200` is the generator someone would
    /// actually write.
    @Test func aWideGeneratorMissesAGenuinelyBrokenEquatable() async {
        var narrow = 0
        var wide = 0
        for seed in UInt64(0) ..< 20 {
            if await sampledCatchesViolation(bound: 3, seed: seed) { narrow += 1 }
            if await sampledCatchesViolation(bound: 200, seed: seed) { wide += 1 }
        }
        #expect(narrow == 20, "the hand-narrowed domain catches it on every seed")
        #expect(wide == 0, "and the realistic one catches it on none")
    }

    /// The same type, the same laws, walked. The carrier is the choice a narrow
    /// generator was making silently, and now the result reports it.
    @Test func walkingTheCarrierCatchesItAtEveryWidth() async {
        for bound in [10, 50, 200] {
            var caught = false
            do {
                _ = try await checkEquatablePropertyLaws(overEvery: carrier(upTo: bound))
            } catch is PropertyLawViolation {
                caught = true
            } catch {
                Issue.record(error)
            }
            #expect(caught, "the walk missed the violation at 0...\(bound)")
        }
    }

    /// And it is *cheaper*, which is the counterintuitive part. Smallest-first
    /// ordering reaches `R(0), R(1), R(2)` almost immediately, so the walk stops
    /// long before it would have to consider eight million triples.
    @Test func theWalkStopsEarlyBecauseTheWitnessIsSmall() async {
        var reported: CheckResult?
        do {
            _ = try await checkEquatablePropertyLaws(overEvery: carrier(upTo: 200))
        } catch let violation as PropertyLawViolation {
            reported = violation.results.first { $0.protocolLaw == "Equatable.transitivity" }
        } catch {
            Issue.record(error)
        }
        let result = try? #require(reported)
        #expect(result?.counterexample?.contains("R(0)") == true)
        // 201 values means 8 120 601 triples exist; the walk examines a handful.
        #expect(result?.coverage?.spaceSize == 8_120_601)
        #expect((result?.trials ?? .max) < 1_000,
                "the witness is small, so the walk should stop almost immediately")
    }

    /// A correct `Equatable` clears the whole carrier, and says so.
    @Test func aCorrectEquatableClearsTheCarrier() async throws {
        let results = try await checkEquatablePropertyLaws(
            overEvery: Every.elements("n", in: 0 ..< 12)
        )
        #expect(results.allSatisfy { !$0.isViolation })
        #expect(results.allSatisfy { $0.coverage?.isComplete == true })
    }

    /// The one place a walked suite checks less than its sampled twin, pinned so
    /// it stays a decision rather than a drift.
    @Test func walkedHashableOmitsOnlyTheDistributionLaw() async throws {
        let carrier = Every.elements("n", in: 0 ..< 12)
        let walked = try await checkHashablePropertyLaws(overEvery: carrier)
        let sampled = try await checkHashablePropertyLaws(
            using: Gen<Int>.int(in: 0 ..< 12), options: LawCheckOptions(budget: .sanity)
        )

        let walkedLaws = Set(walked.map(\.protocolLaw))
        let sampledLaws = Set(sampled.map(\.protocolLaw))
        #expect(sampledLaws.subtracting(walkedLaws) == ["Hashable.distribution"])
        #expect(walkedLaws.subtracting(sampledLaws).isEmpty)
        #expect(walkedLaws.contains("Hashable.equalityConsistency"))
        #expect(walkedLaws.contains("Equatable.transitivity"), "the inherited chain is walked too")
    }

    // MARK: - Reporting the count rather than enforcing it

    /// **The number that makes the gap visible.** A wide generator gives a
    /// passing `Equatable.transitivity` that applied zero times, and until now
    /// nothing said so. The generator draws from every `Int`, so that no run
    /// gets the same value three times.
    @Test func aConditionalLawReportsHowOftenItApplied() async throws {
        let wide = try await checkEquatablePropertyLaws(
            using: Gen<Int>.int(),
            options: LawCheckOptions(budget: .standard)
        )
        let transitivity = try #require(wide.first { $0.protocolLaw == "Equatable.transitivity" })
        #expect(!transitivity.isViolation, "the verdict is unchanged — this is reported, not enforced")
        #expect(transitivity.applications == 0, "and it applied to nothing")

        let narrow = try await checkEquatablePropertyLaws(
            using: Gen<Int>.int(in: 0 ... 3),
            options: LawCheckOptions(budget: .standard)
        )
        let applied = try #require(narrow.first { $0.protocolLaw == "Equatable.transitivity" }?.applications)
        // Exact equality over four values: a chain needs all three draws equal,
        // so P = 1/16 and roughly 60 of 1 000 trials apply the law.
        #expect(applied > 20, "a narrow domain applies it constantly; got \(applied)")
    }

    /// `nil` is load-bearing, as everywhere else in the kit: an unconditional law
    /// is not answering zero, it is not being asked.
    @Test func unconditionalLawsReportNoCountAtAll() async throws {
        let results = try await checkEquatablePropertyLaws(
            using: Gen<Int>.int(in: 0 ... 100), options: LawCheckOptions(budget: .sanity)
        )
        let reflexivity = try #require(results.first { $0.protocolLaw == "Equatable.reflexivity" })
        let transitivity = try #require(results.first { $0.protocolLaw == "Equatable.transitivity" })
        #expect(reflexivity.applications == nil)
        #expect(transitivity.applications != nil)
    }

    /// Walking a carrier applies the law by construction, which is the fix the
    /// count exists to point at.
    @Test func walkingAppliesTheLawByConstruction() async throws {
        let results = try await checkEquatablePropertyLaws(
            overEvery: Every.elements("n", in: 0 ..< 12)
        )
        let applied = try #require(results.first { $0.protocolLaw == "Equatable.transitivity" }?.applications)
        #expect(applied == 12, "one chain per value, x == y == z with all three the same")
    }

    /// The rendered output, because a count nobody reads is not a diagnostic.
    @Test func theCountIsRenderedAndZeroSaysWhatItMeans() {
        let environment = Environment.current(backend: SwiftPropertyBasedBackend())
        func rendered(applications: Int?) -> String {
            ViolationFormatter.format(CheckResult(
                protocolLaw: "Equatable.transitivity",
                tier: .strict,
                trials: 1_000,
                seed: Seed(stateA: 1, stateB: 2, stateC: 3, stateD: 4),
                environment: environment,
                outcome: .passed,
                applications: applications
            ))
        }
        #expect(rendered(applications: 0).contains(
            "Applied: never — the antecedent did not fire, so this pass tested nothing."
        ))
        #expect(rendered(applications: 37).contains("Applied: 37 of 1000."))
        #expect(!rendered(applications: nil).contains("Applied:"))
    }

    // MARK: - Comparable's conditional laws

    /// A well-mixed seed per index. Hand-written states like `(n, 2, 3, 4)` make
    /// xoshiro's first outputs tiny, so the first two draws of a wide range are
    /// often both its lower bound — an equal pair, which is the very thing these
    /// tests count.
    static func mixedSeed(_ index: UInt64) -> Seed {
        var state = index &* 0x9E37_79B9_7F4A_7C15
        func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
        return Seed(stateA: next(), stateB: next(), stateC: next(), stateD: next())
    }

    /// Antisymmetry and transitivity are Comparable's conditional laws, and now
    /// count like the equality ones. Antisymmetry's antecedent is two values the
    /// order calls equivalent, which for `Int` means two equal draws: a wide
    /// domain applies it to nothing, a narrow one constantly.
    @Test func comparableConditionalLawsReportHowOftenTheyApplied() async throws {
        let wide = try await checkComparablePropertyLaws(
            using: Gen<Int>.int(in: -1_000_000 ... 1_000_000),
            options: LawCheckOptions(budget: .standard, seed: Self.mixedSeed(0)),
            laws: .ownOnly
        )
        let antisymmetry = try #require(wide.first { $0.protocolLaw == "Comparable.antisymmetry" })
        #expect(!antisymmetry.isViolation, "the verdict is unchanged — this is reported, not enforced")
        #expect(antisymmetry.applications == 0, "and it applied to nothing")

        let narrow = try await checkComparablePropertyLaws(
            using: Gen<Int>.int(in: 0 ... 3),
            options: LawCheckOptions(budget: .standard),
            laws: .ownOnly
        )
        let applied = try #require(narrow.first { $0.protocolLaw == "Comparable.antisymmetry" }?.applications)
        // Two equal draws from four values: P = 1/4, so about 250 of 1 000.
        #expect(applied > 100, "a narrow domain applies it constantly; got \(applied)")

        // Transitivity's antecedent is common — one triple in six arrives
        // already ordered `x <= y <= z` — but it is conditional, so it counts.
        let transitivity = try #require(wide.first { $0.protocolLaw == "Comparable.transitivity" })
        #expect((transitivity.applications ?? 0) > 0)
        for law in ["Comparable.irreflexivity", "Comparable.totality", "Comparable.operatorConsistency"] {
            let result = try #require(wide.first { $0.protocolLaw == law })
            #expect(result.applications == nil, "\(law) is unconditional, so it is not asked")
        }
    }

    /// An ordering by absolute value, which is antisymmetry's bug exactly: `5`
    /// and `-5` are each `<=` the other, and are not equal.
    struct AbsoluteOrder: Comparable, Sendable, CustomStringConvertible {
        let cents: Int

        static func < (lhs: Self, rhs: Self) -> Bool { abs(lhs.cents) < abs(rhs.cents) }

        var description: String { "A(\(cents))" }
    }

    /// Walked, the pair exists by construction, and smallest-first ordering means
    /// the report is `±1` rather than whichever pair a sample stumbled on.
    @Test func walkingCatchesAnAbsoluteValueOrdering() async throws {
        let carrier = Every.elements(
            "a", in: (-3 ... 3).map(AbsoluteOrder.init(cents:))
        ) { abs($0.cents) }
        let violation = await #expect(throws: PropertyLawViolation.self) {
            try await checkComparablePropertyLaws(overEvery: carrier)
        }
        #expect(violation?.results.map(\.protocolLaw) == ["Comparable.antisymmetry"])
        let counterexample = violation?.results.first?.counterexample ?? ""
        #expect(counterexample.contains("A(-1)") && counterexample.contains("A(1)"),
                "expected the smallest refuting pair; got \(counterexample)")
    }

    /// One assembler serves both entries, so they cannot disagree about which
    /// laws run — including the inherited `Equatable` chain.
    @Test func walkedComparableRunsTheSameLawsAsSampled() async throws {
        let walked = try await checkComparablePropertyLaws(overEvery: Every.elements("n", in: 0 ..< 8))
        let sampled = try await checkComparablePropertyLaws(
            using: Gen<Int>.int(in: 0 ..< 8), options: LawCheckOptions(budget: .sanity)
        )
        #expect(walked.map(\.protocolLaw) == sampled.map(\.protocolLaw))
        #expect(walked.allSatisfy { !$0.isViolation }, "a correct Comparable clears the carrier")
        #expect(walked.allSatisfy { $0.coverage?.isComplete == true }, "and says it covered all of it")
    }

    // MARK: - Generator range (the README's "Laws that need equal values")

    /// `==` compares whole dollars while the synthesized hash uses every cent —
    /// the classic `Hashable` bug: `Set` will hold `$(250)` and `$(299)` both.
    struct DollarMoney: Hashable, Sendable, CustomStringConvertible {
        let cents: Int

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.cents / 100 == rhs.cents / 100 }

        var description: String { "$(\(cents))" }
    }

    /// Of twenty well-mixed seeds at `.standard`, how many runs threw. Callers
    /// pass `.ownOnly` because the inherited `Equatable` laws hold for both
    /// fixtures and would only double the cost.
    private func seedsCaught(_ run: (LawCheckOptions) async throws -> Void) async -> Int {
        var caught = 0
        for index in UInt64(0) ..< 20 {
            do {
                try await run(LawCheckOptions(budget: .standard, seed: Self.mixedSeed(index)))
            } catch is PropertyLawViolation {
                caught += 1
            } catch {
                Issue.record(error)
            }
        }
        return caught
    }

    /// Measured over 100 seeds: ±1 000 000 catches it in about 7 runs of 100, and
    /// any range a few hundred cents wide in every run. The bound on `wide` is
    /// loose on purpose — what it pins is that a wide range mostly misses.
    @Test func aDollarEqualityIsCaughtFromANarrowRangeAndMostlyMissedFromAWideOne() async {
        func check(_ range: ClosedRange<Int>) async -> Int {
            await seedsCaught { options in
                _ = try await checkHashablePropertyLaws(
                    using: Gen<Int>.int(in: range).map(DollarMoney.init(cents:)), options: options, laws: .ownOnly
                )
            }
        }
        let wide = await check(-1_000_000 ... 1_000_000)
        let narrow = await check(0 ... 299)
        #expect(narrow == 20)
        #expect(wide <= 5, "a wide range should mostly miss it; caught \(wide) of 20")

        // The README's walked example: seven values this `==` calls equal.
        await #expect(throws: PropertyLawViolation.self) {
            try await checkHashablePropertyLaws(
                overEvery: Every.elements("m", in: (-3 ... 3).map(DollarMoney.init(cents:)))
            )
        }
    }

    /// Narrowing has to keep the refuting pair reachable. An ordering by absolute
    /// value fails only on a pair like `5` and `-5`, so `0 ... 299` — the range
    /// that catches the dollar bug every time — cannot catch this one at all.
    @Test func narrowingMustKeepTheRefutingPairReachable() async {
        func check(_ range: ClosedRange<Int>) async -> Int {
            await seedsCaught { options in
                _ = try await checkComparablePropertyLaws(
                    using: Gen<Int>.int(in: range).map(AbsoluteOrder.init(cents:)), options: options, laws: .ownOnly
                )
            }
        }
        #expect(await check(-50 ... 50) == 20, "symmetric and narrow: caught every run")
        #expect(await check(-1_000_000 ... 1_000_000) == 0, "wide: two draws never share an absolute value")
        #expect(await check(0 ... 299) == 0, "one-sided: no pair the order confuses exists to draw")
    }
}
