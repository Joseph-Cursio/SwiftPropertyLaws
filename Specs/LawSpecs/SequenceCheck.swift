import Gherkin
import PropertyLawKit

/// Runs the laws of a protocol whose checks take a type through sequences of actions, or of changes.
struct SequenceCheck: Sendable {
    let typeName: String
    let protocolName: String
    /// On random sequences of a length in the range, without what the guards refuse. The guards are given by name.
    let random: @Sendable (ClosedRange<Int>, String?, LawCheckOptions) async throws -> [CheckResult]
    /// On every sequence up to a length, where the kit has such a check.
    let walk: (@Sendable (Int, LawCheckOptions) async throws -> [CheckResult])?

    static func named(_ protocolName: String, for typeName: String) throws -> Self {
        let checks = all.filter { $0.typeName == typeName }
        guard let check = checks.first(where: { $0.protocolName == protocolName }) else {
            let known = LawSteps.list(checks.map(\.protocolName))
            throw StepFailure("\(typeName) has no \(protocolName) check on sequences here. It has: \(known).")
        }
        return check
    }

    /// `InteractionInvariant`'s check, on a reducer that isn't async.
    static func invariant<Invariant: InteractionInvariant & Sendable, Action: CaseIterable & Sendable>(
        _: Invariant.Type,
        from initialState: Invariant.State,
        reducer: @escaping @Sendable (Invariant.State, Action) -> Invariant.State,
        guards: [String: any StatefulGuard<Action>] = [:]
    ) -> Self where Invariant.State: Sendable, Action.AllCases: Sendable & RandomAccessCollection {
        Self(typeName: "\(Invariant.self)", protocolName: "InteractionInvariant") { length, name, options in
            try await checkInteractionInvariantPropertyLaws(
                for: Invariant.self,
                initialState: initialState,
                reducer: reducer,
                length: length,
                statefulGuards: named(name, in: guards),
                options: options
            )
        } walk: { length, options in
            try await checkInteractionInvariantPropertyLaws(
                for: Invariant.self,
                initialState: initialState,
                reducer: reducer,
                overEverySequenceUpTo: length,
                options: options
            )
        }
    }

    /// `ActionIdempotenceInvariant`'s check.
    static func idempotence<Invariant: ActionIdempotenceInvariant & Sendable>(
        _: Invariant.Type,
        from initialState: Invariant.State,
        reducer: @escaping @Sendable (Invariant.State, Invariant.Action) -> Invariant.State
    ) -> Self
    where Invariant.State: Sendable, Invariant.Action: CaseIterable & Sendable,
          Invariant.Action.AllCases: Sendable & RandomAccessCollection {
        Self(typeName: "\(Invariant.self)", protocolName: "ActionIdempotenceInvariant") { length, name, options in
            try await checkActionIdempotenceInvariantPropertyLaws(
                for: Invariant.self,
                initialState: initialState,
                reducer: reducer,
                length: length,
                statefulGuards: named(name, in: [:]),
                options: options
            )
        }
    }

    /// A check of a protocol that takes no guards.
    static func changes<Value>(
        of _: Value.Type,
        _ protocolName: String,
        check: @escaping @Sendable (ClosedRange<Int>, LawCheckOptions) async throws -> [CheckResult]
    ) -> Self {
        Self(typeName: "\(Value.self)", protocolName: protocolName) { length, name, options in
            try expect(name == nil, "\(protocolName)'s check takes no guard.")
            return try await check(length, options)
        }
    }

    private init(
        typeName: String,
        protocolName: String,
        random: @escaping @Sendable (ClosedRange<Int>, String?, LawCheckOptions) async throws -> [CheckResult],
        walk: (@Sendable (Int, LawCheckOptions) async throws -> [CheckResult])? = nil
    ) {
        self.typeName = typeName
        self.protocolName = protocolName
        self.random = random
        self.walk = walk
    }

    private static func named<Action>(
        _ name: String?,
        in guards: [String: any StatefulGuard<Action>]
    ) throws -> [any StatefulGuard<Action>] {
        guard let name else {
            return []
        }
        guard let shown = guards[name] else {
            throw StepFailure("No check here uses the guard \(name).")
        }
        return [shown]
    }
}
