@testable import PropertyLawKit
import Testing

/// A violation says what became of every law of the check that threw it.
@Suite("Every result in a violation")
struct ViolationAllResultsTests {

    /// Its `<` is written as `<=`; its `==` is right.
    private struct Ticket: Comparable {
        let number: Int

        static func < (left: Self, right: Self) -> Bool { left.number <= right.number }
    }

    private static let tickets = Gen<Int>.int(in: 1 ... 5).map(Ticket.init)

    /// What `check` threw. Its warnings are absorbed.
    private func violation(
        from check: @Sendable () async throws -> [CheckResult]
    ) async throws -> PropertyLawViolation {
        var thrown: (any Error)?
        _ = await recordedWarnings {
            do {
                _ = try await check()
            } catch {
                thrown = error
            }
        }
        return try #require(thrown as? PropertyLawViolation)
    }

    private func laws(_ results: [CheckResult]) -> [String] { results.map(\.protocolLaw) }

    private static func law(
        _ name: String, holds: Bool, _ options: LawCheckOptions, tier: StrictnessTier = .strict
    ) async throws -> [CheckResult] {
        try await checkEveryCase(
            of: Every.elements("value", in: [0]), law: name, tier: tier, options: options
        ) { _ in holds }
    }

    @Test("it has the laws that passed and those that only warned, inherited ones too")
    func everyLawIsThere() async throws {
        let violation = try await violation { try await checkComparablePropertyLaws(using: Self.tickets) }
        let passing = try await checkComparablePropertyLaws(using: Gen<Int>.int(in: 1 ... 5))

        #expect(laws(violation.results) == ["Comparable.irreflexivity", "Comparable.operatorConsistency"])
        #expect(laws(violation.allResults) == laws(passing), "every law the check runs, in order")
        #expect(violation.allResults.filter { violation.results.contains($0) } == violation.results)

        let symmetry = try #require(violation.allResults.first { $0.protocolLaw == "Equatable.symmetry" })
        #expect(symmetry.outcome == .passed)
        let totality = try #require(violation.allResults.first { $0.protocolLaw == "Comparable.totality" })
        #expect(totality.isViolation)
    }

    @Test("the report is still only about the laws that threw")
    func theReportIsUnchanged() async throws {
        let violation = try await violation { try await checkComparablePropertyLaws(using: Self.tickets) }
        #expect(violation.description == PropertyLawViolation(results: violation.results).description)
        #expect(!violation.description.contains("Equatable.symmetry"))
    }

    @Test("without a full list, it is the failures")
    func onlyFailuresGiven() async throws {
        let failures = try await violation { try await Self.law("Spike.law", holds: false, .init()) }.results
        #expect(PropertyLawViolation(results: failures).allResults == failures)
    }

    /// The walk reads the full list, and would have passed.
    @Test("a failure left out of the full list is added, so a walk still throws it")
    func anIncompleteList() async throws {
        let violation = try await violation {
            try await checkEveryCarrier(of: Every.elements("carrier", in: 1 ... 2)) { carrier, options in
                let passed = try await Self.law("Spike.passes", holds: true, options)
                do {
                    return try await passed + Self.law("Spike.throws", holds: carrier != 2, options)
                } catch let violation as PropertyLawViolation {
                    throw PropertyLawViolation(results: violation.results, allResults: passed)
                }
            }
        }
        #expect(laws(violation.results) == ["Spike.throws"])
    }

    @Test("a skipped law and an accepted failure keep their outcomes")
    func suppressedLaws() async throws {
        let violation = try await violation {
            try await checkComparablePropertyLaws(using: Self.tickets, options: LawCheckOptions(suppressions: [
                .skip(.equatable(.symmetry), reason: "slow"),
                .intentionalViolation(.comparable(.irreflexivity), reason: "known"),
            ]))
        }
        #expect(laws(violation.results) == ["Comparable.operatorConsistency"])
        let skipped = try #require(violation.allResults.first { $0.protocolLaw == "Equatable.symmetry" })
        #expect(skipped.outcome == .suppressed(reason: "slow"))
        #expect(skipped.neverRan)
        let accepted = try #require(violation.allResults.first { $0.protocolLaw == "Comparable.irreflexivity" })
        #expect(accepted.outcome != .passed && !accepted.isViolation && !accepted.neverRan)
    }

    @Test("a law refused for its budget says that it never ran")
    func refusedLaws() async throws {
        let violation = try await violation {
            try await checkComparablePropertyLaws(
                using: Self.tickets, options: LawCheckOptions(budget: .custom(trials: 0))
            )
        }
        let noneRan = violation.allResults.allSatisfy(\.neverRan)
        #expect(noneRan)
    }

    // MARK: - Carrier walks

    /// The walk stops at carrier 2, so nothing says that `Spike.passes` holds on carrier 3.
    @Test("a carrier walk leaves out the laws that had passed, and keeps the failures")
    func aWalkThatStopped() async throws {
        let violation = try await violation {
            try await checkEveryCarrier(of: Every.elements("carrier", in: 1 ... 3)) { carrier, options in
                try await Self.law("Spike.passes", holds: true, options)
                    + Self.law("Spike.warns", holds: carrier != 1, options, tier: .conventional)
                    + Self.law("Spike.throws", holds: carrier != 2, options)
            }
        }
        #expect(laws(violation.results) == ["Spike.throws"])
        #expect(laws(violation.allResults) == ["Spike.warns", "Spike.throws"])
    }

    /// Its coverage says 2 of 2 carriers, and `Spike.second` ran on one.
    @Test("a walk that stopped at its last carrier leaves them out too")
    func aWalkThatStoppedAtTheEnd() async throws {
        let violation = try await violation {
            try await checkEveryCarrier(of: Every.elements("carrier", in: 1 ... 2)) { carrier, options in
                try await Self.law("Spike.first", holds: carrier != 2, options)
                    + Self.law("Spike.second", holds: true, options)
            }
        }
        #expect(violation.allResults.first?.coverage?.isComplete == true)
        #expect(laws(violation.allResults) == ["Spike.first"])
    }

    @Test("a walk keeps a warning from the check that threw, and warns about it once")
    func aWarningBesideTheThrow() async throws {
        let thrown = Kept()
        let warnings = await recordedWarnings {
            do {
                try await checkEveryCarrier(of: Every.elements("carrier", in: [1])) { _, options in
                    try await checkComparablePropertyLaws(using: Self.tickets, options: options)
                }
            } catch {
                await thrown.keep(error as? PropertyLawViolation)
            }
        }
        #expect(lawsReported(in: warnings) == ["Comparable.totality"])
        let violation = try #require(await thrown.violation)
        #expect(laws(violation.allResults) == [
            "Comparable.irreflexivity", "Comparable.totality", "Comparable.operatorConsistency",
        ])
    }

    private actor Kept {
        private(set) var violation: PropertyLawViolation?

        func keep(_ violation: PropertyLawViolation?) { self.violation = violation }
    }

    /// Carrier 0 gets a budget of no trials, so the law is refused there.
    @Test("a carrier that refuted a law is reported over one that refused to check it")
    func aRefusalBeforeAFailure() async throws {
        var results: [CheckResult] = []
        _ = try await recordedWarnings {
            results = try await checkEveryCarrier(of: Every.elements("n", in: 0 ... 2)) { trials, _ in
                [
                    await runUnaryLaw(
                        "Spike.law", generator: Gen<Int>.int(in: 0 ... 9),
                        options: LawCheckOptions(budget: .custom(trials: trials)),
                        property: { _ in false }, formatCounterexample: { _, _ in "refuted" }, tier: .conventional
                    ),
                ]
            }
        }
        let law = try #require(results.first)
        #expect(!law.neverRan)
        #expect(law.counterexample == "n=1 — refuted")
    }

    /// The suite's check ignores the walk's enforcement, and only warned about it.
    @Test("a strict walk throws the Conventional failure beside a Strict one")
    func aStrictWalkOverALaxSuite() async throws {
        let violation = try await violation {
            try await checkEveryCarrier(
                of: Every.elements("carrier", in: [1]), options: LawCheckOptions(enforcement: .strict)
            ) { _, _ in
                try await checkComparablePropertyLaws(using: Self.tickets, options: LawCheckOptions(budget: .sanity))
            }
        }
        #expect(laws(violation.results).contains("Comparable.totality"))
    }

    /// The suite is stricter than the walk, so its check throws and the walk goes on.
    @Test("a walk that goes on counts the laws that passed beside a failure")
    func aWalkThatGoesOn() async throws {
        var results: [CheckResult] = []
        let warnings = try await recordedWarnings {
            results = try await checkEveryCarrier(of: Every.elements("carrier", in: 1 ... 3)) { carrier, options in
                var strict = options
                strict.enforcement = .strict
                return try await runPropertyLawSuite(options: strict) {
                    var inherited = strict
                    inherited.leavesReportingToCaller = true
                    return try await Self.law("Spike.passes", holds: true, inherited)
                        + Self.law("Spike.warns", holds: carrier == 1, inherited, tier: .conventional)
                }
            }
        }
        let passed = try #require(results.first { $0.protocolLaw == "Spike.passes" })
        #expect(passed.outcome == .passed)
        #expect(passed.trials == 3, "one for each carrier")
        #expect(lawsReported(in: warnings) == ["Spike.warns", "Spike.warns"])
    }
}
