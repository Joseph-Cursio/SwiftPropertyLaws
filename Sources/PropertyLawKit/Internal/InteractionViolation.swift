/// What broke a rule about interactions, in the words of the report.
///
/// A check of a reducer that isn't async returns `false` and runs the reducer
/// again to write its report. The report of a law is written by a closure that
/// can't await, so a check of an async reducer throws this instead, from the run
/// that failed.
internal struct InteractionViolation: Error, CustomStringConvertible {
    let description: String

    static func initialState<State>(_ state: State) -> Self {
        Self(
            description: "Invariant violated by initial state \(state) "
                + "(before any actions applied)."
        )
    }

    /// `actions` are the ones applied so far. The last of them broke the rule.
    static func lastStep<Action, State>(of actions: [Action], resultingState: State) -> Self {
        Self(
            description: "Invariant violated at step \(actions.count) "
                + "after applying actions \(actions); "
                + "resulting state: \(resultingState)."
        )
    }

    static func notIdempotent<Action, State>(
        _ action: Action,
        on state: State,
        reachedVia actions: [Action],
        once: State,
        twice: State
    ) -> Self {
        Self(
            description: "Action \(action) is NOT idempotent on state "
                + "\(state) (reached via \(actions)). "
                + "reducer(reducer(s, a), a) = \(twice); "
                + "reducer(s, a) = \(once)."
        )
    }
}
