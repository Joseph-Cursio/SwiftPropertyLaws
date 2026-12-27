import PropertyBased
@testable import PropertyLawKit
import Testing

/// A normal CaseIterable enum — synthesized allCases is well-formed.
enum TrafficLight: CaseIterable, Hashable, Sendable {
    case red, yellow, green
}

struct CaseIterableLawsTests {

    @Test func synthesizedEnumPassesExactlyOnce() async throws {
        let results = try await checkCaseIterablePropertyLaws(
            for: TrafficLight.self,
            using: Gen<TrafficLight>.trafficLight(),
            options: LawCheckOptions(budget: .sanity)
        )
        for result in results {
            #expect(result.isViolation == false, "\(result.protocolLaw) should pass for TrafficLight")
        }
    }

    @Test func exactlyOnceIsTheOnlyOwnLaw() async throws {
        let results = try await checkCaseIterablePropertyLaws(
            for: TrafficLight.self,
            using: Gen<TrafficLight>.trafficLight(),
            options: LawCheckOptions(budget: .sanity)
        )
        #expect(results.count == 1)
        #expect(results[0].protocolLaw == "CaseIterable.exactlyOnce")
        #expect(results[0].tier == .strict)
    }

    private func counterexample<Value: CaseIterable & Hashable & Sendable>(
        for _: Value.Type,
        given values: [Value]
    ) async throws -> String? {
        do {
            try await checkCaseIterablePropertyLaws(
                using: Gen<Value?>.element(of: values).compactMap(\.self),
                options: LawCheckOptions(budget: .sanity)
            )
            return nil
        } catch let violation as PropertyLawViolation {
            return try #require(violation.results.first?.counterexample)
        }
    }

    /// `allCases` was only looked at for a case listed twice.
    @Test func aCaseLeftOutIsReported() async throws {
        let message = try await counterexample(for: ForgottenCase.self, given: [.free, .team, .business])
        #expect(message == "T.allCases has 2 entries and leaves out business, which the generator gave")
    }

    /// The law can only know of a case that it is given.
    @Test func aCaseTheGeneratorNeverGivesIsNotReported() async throws {
        #expect(try await counterexample(for: ForgottenCase.self, given: ForgottenCase.allCases) == nil)
    }

    /// A generator that draws from an empty list looks for a value for ever, so
    /// it isn't run.
    @Test func anEmptyListIsReportedWithoutRunningTheGenerator() async throws {
        let message = try await counterexample(for: NoCasesListed.self, given: NoCasesListed.allCases)
        #expect(message == "T.allCases is empty")
    }

    @Test func bothFaultsAreReportedTogether() async throws {
        let message = try #require(try await counterexample(for: SwappedCase.self, given: [.business]))
        #expect(message.contains("only 2 unique values"), "got \(message)")
        #expect(message.contains("leaves out business"), "got \(message)")
    }
}

extension Gen where Value == TrafficLight {
    static func trafficLight() -> Generator<TrafficLight, some SendableSequenceType> {
        Gen<TrafficLight?>.element(of: TrafficLight.allCases).compactMap(\.self)
    }
}
