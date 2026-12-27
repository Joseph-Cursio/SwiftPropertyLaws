import PropertyBased
@testable import PropertyLawKit
import Testing

/// v2.5.0 — tests for the async-reducer overloads of the
/// interaction-invariant harnesses. Reuses the sync suite's
/// fixtures (`TwoFlag*`, `Counter*`) with the reducers lifted to
/// `async` — the awaited path must accept what the sync path
/// accepts and reject what it rejects.
struct InteractionInvariantAsyncLawsTests {

    // MARK: - State-predicate harness

    @Test func asyncStateInvariantHoldsAcrossAllActions() async throws {
        let results = try await checkInteractionInvariantPropertyLaws(
            for: TwoFlagCardinality.self,
            initialState: TwoFlagState(showsA: false, showsB: false),
            reducer: { state, action async in TwoFlagFeature.reduce(state, action) },
            options: LawCheckOptions(budget: .sanity)
        )
        #expect(results.count == 1)
        #expect(results.allSatisfy { $0.isViolation == false })
        #expect(results[0].tier == .strict)
        #expect(results[0].protocolLaw == "InteractionInvariant.invariantHoldsAfterEachStep")
    }

    @Test func asyncStateInvariantViolatedThrows() async throws {
        await #expect(throws: PropertyLawViolation.self) {
            _ = try await checkInteractionInvariantPropertyLaws(
                for: TwoFlagCardinality.self,
                initialState: TwoFlagState(showsA: false, showsB: false),
                reducer: { state, action async in TwoFlagFaultyFeature.reduce(state, action) },
                options: LawCheckOptions(budget: .sanity)
            )
        }
    }

    @Test func asyncInitialStateViolationDetectedWithEmptySequence() async throws {
        await #expect(throws: PropertyLawViolation.self) {
            _ = try await checkInteractionInvariantPropertyLaws(
                for: TwoFlagCardinality.self,
                initialState: TwoFlagState(showsA: true, showsB: true),
                reducer: { state, action async in TwoFlagFeature.reduce(state, action) },
                length: 0...0,
                options: LawCheckOptions(budget: .sanity)
            )
        }
    }

    // MARK: - ActionIdempotence harness

    @Test func asyncActionIdempotenceHoldsForHonestConformer() async throws {
        let results = try await checkActionIdempotenceInvariantPropertyLaws(
            for: CounterIdempotence.self,
            initialState: CounterState(value: 0, sub: 0),
            reducer: { state, action async in CounterFeature.reduce(state, action) },
            options: LawCheckOptions(budget: .sanity)
        )
        #expect(results.count == 1)
        #expect(results.allSatisfy { $0.isViolation == false })
        #expect(results[0].protocolLaw == "ActionIdempotenceInvariant.doubleApplicationEqualsSingle")
    }

    @Test func asyncActionIdempotenceLyingConformerThrows() async throws {
        await #expect(throws: PropertyLawViolation.self) {
            _ = try await checkActionIdempotenceInvariantPropertyLaws(
                for: CounterIdempotenceLying.self,
                initialState: CounterState(value: 0, sub: 0),
                reducer: { state, action async in CounterFeature.reduce(state, action) },
                options: LawCheckOptions(budget: .sanity)
            )
        }
    }

    // MARK: - A genuinely suspending reducer

    @Test func genuinelySuspendingReducerRunsTheLaw() async throws {
        // The overloads must handle a reducer that actually suspends,
        // not just a sync closure lifted to async.
        let results = try await checkInteractionInvariantPropertyLaws(
            for: TwoFlagCardinality.self,
            initialState: TwoFlagState(showsA: false, showsB: false),
            reducer: { state, action async in
                await Task.yield()
                return TwoFlagFeature.reduce(state, action)
            },
            options: LawCheckOptions(budget: .sanity)
        )
        #expect(results.allSatisfy { $0.isViolation == false })
    }

    // MARK: - What the report says

    /// The seed makes both checks draw the same actions. `reducer` is the same
    /// function in both, once with an await.
    private let seeded = LawCheckOptions(budget: .sanity, seed: Seed(stateA: 11, stateB: 22, stateC: 33, stateD: 44))

    private func counterexample(
        _ check: () async throws -> [CheckResult]
    ) async throws -> String {
        let violation = await #expect(throws: PropertyLawViolation.self) { try await check() }
        return try #require(violation?.results.first?.counterexample)
    }

    @Test func theFailingStepIsNamedAsForAnyOtherReducer() async throws {
        let start = TwoFlagState(showsA: false, showsB: false)
        let plain = try await counterexample {
            try await checkInteractionInvariantPropertyLaws(
                for: TwoFlagCardinality.self,
                initialState: start,
                reducer: { state, action in TwoFlagFaultyFeature.reduce(state, action) },
                options: seeded
            )
        }
        let awaited = try await counterexample {
            try await checkInteractionInvariantPropertyLaws(
                for: TwoFlagCardinality.self,
                initialState: start,
                reducer: { state, action async in
                    await Task.yield()
                    return TwoFlagFaultyFeature.reduce(state, action)
                },
                options: seeded
            )
        }
        #expect(awaited == plain)
        #expect(awaited.contains("Invariant violated at step"), "\(awaited)")
    }

    @Test func theInitialStateIsNamedWhenItBreaksTheRule() async throws {
        let text = try await counterexample {
            try await checkInteractionInvariantPropertyLaws(
                for: TwoFlagCardinality.self,
                initialState: TwoFlagState(showsA: true, showsB: true),
                reducer: { state, action async in TwoFlagFeature.reduce(state, action) },
                options: seeded
            )
        }
        #expect(text.hasPrefix("Invariant violated by initial state"), "\(text)")
    }

    @Test func theActionThatIsNotIdempotentIsNamedAsForAnyOtherReducer() async throws {
        let start = CounterState(value: 0, sub: 0)
        let plain = try await counterexample {
            try await checkActionIdempotenceInvariantPropertyLaws(
                for: CounterIdempotenceLying.self,
                initialState: start,
                reducer: { state, action in CounterFeature.reduce(state, action) },
                options: seeded
            )
        }
        let awaited = try await counterexample {
            try await checkActionIdempotenceInvariantPropertyLaws(
                for: CounterIdempotenceLying.self,
                initialState: start,
                reducer: { state, action async in
                    await Task.yield()
                    return CounterFeature.reduce(state, action)
                },
                options: seeded
            )
        }
        #expect(awaited == plain)
        #expect(awaited.contains("Action increment is NOT idempotent"), "\(awaited)")
    }

    private actor FailsOnThirdCall {
        private var calls = 0

        func reduce() -> TwoFlagState {
            calls += 1
            return TwoFlagState(showsA: calls == 3, showsB: calls == 3)
        }
    }

    /// Running the reducer again would find nothing wrong here.
    @Test func theStepComesFromTheRunThatFailed() async throws {
        let server = FailsOnThirdCall()
        let text = try await counterexample {
            try await checkInteractionInvariantPropertyLaws(
                for: TwoFlagCardinality.self,
                initialState: TwoFlagState(showsA: false, showsB: false),
                reducer: { (_: TwoFlagState, _: TwoFlagAction) async in await server.reduce() },
                length: 5...5,
                options: seeded
            )
        }
        #expect(text.hasPrefix("Invariant violated at step 3 "), "\(text)")
    }

    /// Reports a failure without the error that the law threw.
    private struct ForgetsTheError: PropertyBackend {
        let identifier = "forgets-the-error"

        func check<Input: Sendable>(
            trials: Int,
            seed: Seed?,
            sample: @Sendable (inout Xoshiro) -> Input,
            property: @Sendable (Input) async throws -> Bool
        ) async -> BackendCheckResult<Input> {
            let result = await SwiftPropertyBasedBackend().check(
                trials: trials, seed: seed, sample: sample, property: property
            )
            guard case let .failed(trialsRun, initialSeed, input, _) = result else { return result }
            return .failed(trialsRun: trialsRun, initialSeed: initialSeed, failingInput: input, thrownError: nil)
        }
    }

    @Test func aBackendThatDropsTheErrorStillGetsAReport() async throws {
        let options = LawCheckOptions(budget: .sanity, backend: ForgetsTheError())
        let step = try await counterexample {
            try await checkInteractionInvariantPropertyLaws(
                for: TwoFlagCardinality.self,
                initialState: TwoFlagState(showsA: false, showsB: false),
                reducer: { state, action async in TwoFlagFaultyFeature.reduce(state, action) },
                options: options
            )
        }
        #expect(step.contains("The backend didn't pass on the step."), "\(step)")
        let start = try await counterexample {
            try await checkInteractionInvariantPropertyLaws(
                for: TwoFlagCardinality.self,
                initialState: TwoFlagState(showsA: true, showsB: true),
                reducer: { state, action async in TwoFlagFeature.reduce(state, action) },
                options: options
            )
        }
        #expect(start.hasPrefix("Invariant violated by initial state"), "\(start)")
        let action = try await counterexample {
            try await checkActionIdempotenceInvariantPropertyLaws(
                for: CounterIdempotenceLying.self,
                initialState: CounterState(value: 0, sub: 0),
                reducer: { state, action async in CounterFeature.reduce(state, action) },
                options: options
            )
        }
        #expect(action.contains("The backend didn't pass on which."), "\(action)")
    }
}
