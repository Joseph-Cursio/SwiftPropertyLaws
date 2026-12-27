import PropertyBased

// v2.5.0 — async-reducer overloads of the two interaction-invariant
// harnesses. Follow-through on the reducer-path async slice:
// swift-infer's verify-interaction now admits `@ClockDeterministic`
// async reducers, so the CI-side harness must be able to drive the
// same reducers. Same laws, same `protocolLaw` strings — only the
// reducer call is awaited.
//
// The other harnesses run the reducer again inside `formatCounterexample`
// to find the failing step. That closure is synchronous, so it can't run an
// async reducer. These laws throw an `InteractionViolation` at the step that
// breaks the rule instead, and the report is what they threw.

/// Async-reducer overload of `checkInteractionInvariantPropertyLaws`.
/// One Strict-tier law per call — `invariantHoldsAfterEachStep` —
/// checked against the initial state AND after every awaited action.
@discardableResult
public func checkInteractionInvariantPropertyLaws<
    Invariant: InteractionInvariant & Sendable,
    Action: CaseIterable & Sendable
>(
    for invariant: Invariant.Type = Invariant.self,
    initialState: Invariant.State,
    reducer: @escaping @Sendable (Invariant.State, Action) async -> Invariant.State,
    length: ClosedRange<Int> = ActionSequenceFactory.defaultLength,
    statefulGuards: [any StatefulGuard<Action>] = [],
    options: LawCheckOptions = LawCheckOptions()
) async throws -> [CheckResult]
where
    Invariant.State: Sendable,
    Action.AllCases: Sendable & RandomAccessCollection {
    try await runPropertyLawSuite(options: options) {
        [
            await checkInvariantHoldsAfterEachStepAsync(
                invariant: invariant,
                initialState: initialState,
                reducer: reducer,
                length: length,
                statefulGuards: statefulGuards,
                options: options
            ),
        ]
    }
}

/// Async-reducer overload of `checkActionIdempotenceInvariantPropertyLaws`.
/// Per PRD §5.2: drive the reducer to an arbitrary reachable state, then
/// for each `a ∈ idempotentActions` assert the awaited double-application
/// equality `reduce(reduce(s, a), a) == reduce(s, a)`.
@discardableResult
public func checkActionIdempotenceInvariantPropertyLaws<
    Invariant: ActionIdempotenceInvariant & Sendable
>(
    for invariant: Invariant.Type = Invariant.self,
    initialState: Invariant.State,
    reducer: @escaping @Sendable (Invariant.State, Invariant.Action) async -> Invariant.State,
    length: ClosedRange<Int> = ActionSequenceFactory.defaultLength,
    statefulGuards: [any StatefulGuard<Invariant.Action>] = [],
    options: LawCheckOptions = LawCheckOptions()
) async throws -> [CheckResult]
where
    Invariant.State: Sendable,
    Invariant.Action: CaseIterable & Sendable,
    Invariant.Action.AllCases: Sendable & RandomAccessCollection {
    try await runPropertyLawSuite(options: options) {
        [
            await checkActionIdempotenceDoubleApplicationAsync(
                invariant: invariant,
                initialState: initialState,
                reducer: reducer,
                length: length,
                statefulGuards: statefulGuards,
                options: options
            ),
        ]
    }
}

// MARK: - Per-law internals

// Mirror the sync per-law helpers' 6-parameter shape; the leading
// `invariant: Invariant.Type` is load-bearing for type inference.
// swiftlint:disable function_parameter_count

private func checkInvariantHoldsAfterEachStepAsync<
    Invariant: InteractionInvariant & Sendable,
    Action: CaseIterable & Sendable
>(
    invariant _: Invariant.Type,
    initialState: Invariant.State,
    reducer: @escaping @Sendable (Invariant.State, Action) async -> Invariant.State,
    length: ClosedRange<Int>,
    statefulGuards: [any StatefulGuard<Action>],
    options: LawCheckOptions
) async -> CheckResult
where
    Invariant.State: Sendable,
    Action.AllCases: Sendable & RandomAccessCollection {
    let sequenceGen = ActionSequenceFactory.actionSequence(
        forCaseIterable: Action.self,
        length: length,
        statefulGuards: statefulGuards
    )
    return await PerLawDriver.run(
        protocolLaw: "InteractionInvariant.invariantHoldsAfterEachStep",
        tier: .strict,
        options: options,
        check: LawCheck(
            sample: { rng in sequenceGen.run(using: &rng) },
            property: { actions in
                var state = initialState
                if !Invariant.invariantHolds(in: state) { return false }
                for (index, action) in actions.enumerated() {
                    state = await reducer(state, action)
                    if !Invariant.invariantHolds(in: state) {
                        let applied = Array(actions.prefix(index + 1))
                        throw InteractionViolation.lastStep(of: applied, resultingState: state)
                    }
                }
                return true
            },
            // The initial state needs no reducer. For a step, only a custom
            // backend can leave the error out.
            formatCounterexample: { actions, error in
                if let error { return error.message }
                if !Invariant.invariantHolds(in: initialState) {
                    return InteractionViolation.initialState(initialState).description
                }
                return "Invariant violated while applying actions \(actions) "
                    + "to initial state \(initialState). The backend "
                    + "didn't pass on the step."
            }
        )
    )
}

private func checkActionIdempotenceDoubleApplicationAsync<
    Invariant: ActionIdempotenceInvariant & Sendable
>(
    invariant _: Invariant.Type,
    initialState: Invariant.State,
    reducer: @escaping @Sendable (Invariant.State, Invariant.Action) async -> Invariant.State,
    length: ClosedRange<Int>,
    statefulGuards: [any StatefulGuard<Invariant.Action>],
    options: LawCheckOptions
) async -> CheckResult
where
    Invariant.State: Sendable,
    Invariant.Action: CaseIterable & Sendable,
    Invariant.Action.AllCases: Sendable & RandomAccessCollection {
    let sequenceGen = ActionSequenceFactory.actionSequence(
        forCaseIterable: Invariant.Action.self,
        length: length,
        statefulGuards: statefulGuards
    )
    return await PerLawDriver.run(
        protocolLaw: "ActionIdempotenceInvariant.doubleApplicationEqualsSingle",
        tier: .strict,
        options: options,
        check: LawCheck(
            sample: { rng in sequenceGen.run(using: &rng) },
            property: { actions in
                var state = initialState
                for action in actions {
                    state = await reducer(state, action)
                }
                for idempotent in Invariant.idempotentActions {
                    let once = await reducer(state, idempotent)
                    let twice = await reducer(once, idempotent)
                    if once != twice {
                        throw InteractionViolation.notIdempotent(
                            idempotent, on: state, reachedVia: actions, once: once, twice: twice
                        )
                    }
                }
                return true
            },
            // Only a custom backend can leave the error out.
            formatCounterexample: { actions, error in
                error?.message
                    ?? "An action in \(Invariant.idempotentActions) is NOT idempotent "
                    + "on the state reached via \(actions) from initial state "
                    + "\(initialState). The backend didn't pass on which."
            }
        )
    )
}

// swiftlint:enable function_parameter_count
