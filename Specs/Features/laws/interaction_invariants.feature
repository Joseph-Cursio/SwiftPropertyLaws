Feature: Checking that an app's state never breaks a rule
  A reducer takes the app's state and an action, and returns the new state. A rule about that state, such as "only one
  sheet is open", is a type that conforms to one of the kit's invariant protocols. Its check starts from the first state,
  sends the reducer one action after another, and looks at the state after each of them.

  Rule: The rule must hold at the start and after every action

    Scenario: The reducer always keeps it
      Given the type:
        """swift
        struct LastSheetWins: CardinalityInvariant {
            struct State {
                var showsCart = false
                var showsHelp = false
            }

            enum Action: CaseIterable {
                case openCart, openHelp, close
            }

            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { _, action in
                switch action {
                case .openCart: State(showsCart: true)
                case .openHelp: State(showsHelp: true)
                case .close: State()
                }
            }

            static func invariantHolds(in state: State) -> Bool {
                !(state.showsCart && state.showsHelp)
            }
        }
        """
      When the InteractionInvariant laws are checked on every sequence of up to 4 actions
      Then every law holds in every case there is:
        | law                                              | cases |
        | InteractionInvariant.invariantHoldsAfterEachStep | 121   |

    Scenario: The report gives the shortest way to break it
      Given the type:
        """swift
        struct OneSheetAtATime: CardinalityInvariant {
            struct State {
                var showsCart = false
                var showsHelp = false
            }

            enum Action: CaseIterable {
                case openCart, openHelp, close
            }

            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { state, action in
                switch action {
                case .openCart: State(showsCart: true)
                case .openHelp: State(showsCart: state.showsCart, showsHelp: true)
                case .close: State()
                }
            }

            static func invariantHolds(in state: State) -> Bool {
                !(state.showsCart && state.showsHelp)
            }
        }
        """
      When the InteractionInvariant laws are checked on every sequence of up to 4 actions
      Then the check throws, naming these laws:
        | law                                              | tier   |
        | InteractionInvariant.invariantHoldsAfterEachStep | Strict |
      And the counterexample to "InteractionInvariant.invariantHoldsAfterEachStep" mentions "Invariant violated at step 2 after applying actions [LawSpecs.OneSheetAtATime.Action.openCart, LawSpecs.OneSheetAtATime.Action.openHelp]; resulting state: State(showsCart: true, showsHelp: true)."

    Scenario: The first state breaks it already
      Given the type:
        """swift
        struct SelectedTabIsOpen: ReferentialIntegrityInvariant {
            struct State {
                var open = ["Home"]
                var selected: String? = "Inbox"
            }

            enum Action: CaseIterable {
                case deselect
            }

            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { state, _ in
                State(open: state.open, selected: nil)
            }

            static func invariantHolds(in state: State) -> Bool {
                state.selected.map(state.open.contains) ?? true
            }
        }
        """
      When the InteractionInvariant laws are checked on every sequence of up to 2 actions
      Then the check throws, naming these laws:
        | law                                              | tier   |
        | InteractionInvariant.invariantHoldsAfterEachStep | Strict |
      And the counterexample to "InteractionInvariant.invariantHoldsAfterEachStep" mentions 'Invariant violated by initial state State(open: ["Home"], selected: Optional("Inbox"))'

    # Each sequence tried is two taps. The second hides the spinner that the first showed too early.
    Scenario: A break counts even when the next action repairs it
      Given the type:
        """swift
        struct SpinnerMeansLoading: BiconditionalInvariant {
            struct State {
                var showsSpinner = false
                var request: String?
            }

            enum Action: CaseIterable {
                case tapRefresh
            }

            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { state, _ in
                State(showsSpinner: !state.showsSpinner)
            }

            static func invariantHolds(in state: State) -> Bool {
                state.showsSpinner == (state.request != nil)
            }
        }
        """
      When the InteractionInvariant laws are checked on random sequences of 2 to 2 actions
      Then the check throws, naming these laws:
        | law                                              | tier   |
        | InteractionInvariant.invariantHoldsAfterEachStep | Strict |
      And the counterexample to "InteractionInvariant.invariantHoldsAfterEachStep" mentions "Invariant violated at step 1"

    # The check of an async reducer reports every action of the sequence, and says that a replay with the same seed
    # gives "the step-level detail". A replay prints the same text again.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/198
    @wip
    Scenario: An async reducer's failure names the step that broke it
      Given the type:
        """swift
        struct UploadStaysUnderLimit: InteractionInvariant {
            struct State {
                var megabytes = 0
            }

            enum Action: CaseIterable {
                case addPhoto
            }

            static let initialState = State()

            static let reducer: @Sendable (State, Action) async -> State = { state, _ in
                await Task.yield()
                return State(megabytes: state.megabytes + 5)
            }

            static func invariantHolds(in state: State) -> Bool {
                state.megabytes <= 10
            }
        }
        """
      When the InteractionInvariant laws are checked on random sequences of 5 to 5 actions
      Then the check throws, naming these laws:
        | law                                              | tier   |
        | InteractionInvariant.invariantHoldsAfterEachStep | Strict |
      And the counterexample to "InteractionInvariant.invariantHoldsAfterEachStep" mentions "at step 3"

  # The buttons that open a sheet are disabled while one is open, so nobody can open a second.
  Rule: A guard leaves out the actions a person could not take

    Scenario: Without the actions it refuses, the reducer keeps the rule
      Given the type:
        """swift
        struct OneSheetAtATime: CardinalityInvariant {
            struct State {
                var showsCart = false
                var showsHelp = false
            }

            enum Action: CaseIterable {
                case openCart, openHelp, close
            }

            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { state, action in
                switch action {
                case .openCart: State(showsCart: true)
                case .openHelp: State(showsCart: state.showsCart, showsHelp: true)
                case .close: State()
                }
            }

            static func invariantHolds(in state: State) -> Bool {
                !(state.showsCart && state.showsHelp)
            }
        }
        """
      And the guard:
        """swift
        struct OpensWhenClosed: StatefulGuard {
            func wouldAllow(_ next: OneSheetAtATime.Action, given history: [OneSheetAtATime.Action]) -> Bool {
                next == .close || (history.last ?? .close) == .close
            }
        }
        """
      When the InteractionInvariant laws are checked on random sequences of 0 to 16 actions
      Then every law holds:
        | law                                              |
        | InteractionInvariant.invariantHoldsAfterEachStep |

  Rule: An action that is declared idempotent changes nothing the second time

    Scenario: Showing the unread messages twice
      Given the type:
        """swift
        struct ShowingAFilterTwice: ActionIdempotenceInvariant {
            struct State: Equatable {
                var pages = 1
                var showsUnreadOnly = false
            }

            enum Action: CaseIterable {
                case showUnread, loadMore
            }

            static let idempotentActions: Set<Action> = [.showUnread]
            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { state, action in
                switch action {
                case .showUnread: State(pages: state.pages, showsUnreadOnly: true)
                case .loadMore: State(pages: state.pages + 1, showsUnreadOnly: state.showsUnreadOnly)
                }
            }
        }
        """
      When the ActionIdempotenceInvariant laws are checked on random sequences of 0 to 16 actions
      Then every law holds:
        | law                                                      |
        | ActionIdempotenceInvariant.doubleApplicationEqualsSingle |

    # The action fails from the first state, with nothing before it, yet the report lists all the actions drawn. The
    # checks of `ValueSemantic`, `DefensiveCopy` and `StableIdentity` shorten theirs. Should this one?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/199
    @undecided
    Scenario: Loading another page twice, after four actions that don't matter
      Given the type:
        """swift
        struct LoadingMoreTwice: ActionIdempotenceInvariant {
            struct State: Equatable {
                var pages = 1
            }

            enum Action: CaseIterable {
                case loadMore
            }

            static let idempotentActions: Set<Action> = [.loadMore]
            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { state, _ in
                State(pages: state.pages + 1)
            }
        }
        """
      When the ActionIdempotenceInvariant laws are checked on random sequences of 4 to 4 actions
      Then the check throws, naming these laws:
        | law                                                      | tier   |
        | ActionIdempotenceInvariant.doubleApplicationEqualsSingle | Strict |
      And the counterexample to "ActionIdempotenceInvariant.doubleApplicationEqualsSingle" mentions "Action loadMore is NOT idempotent on state State(pages: 5) (reached via [LawSpecs.LoadingMoreTwice.Action.loadMore, LawSpecs.LoadingMoreTwice.Action.loadMore, LawSpecs.LoadingMoreTwice.Action.loadMore, LawSpecs.LoadingMoreTwice.Action.loadMore])"

    # Nothing was compared. The kit refuses a budget of no trials because it would check nothing, but calls this valid.
    # Should it warn?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/200
    @undecided
    Scenario: A type that declares no idempotent action passes
      Given the type:
        """swift
        struct NothingIsIdempotent: ActionIdempotenceInvariant {
            struct State: Equatable {
                var pages = 1
            }

            enum Action: CaseIterable {
                case loadMore
            }

            static let idempotentActions: Set<Action> = []
            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { state, _ in
                State(pages: state.pages + 1)
            }
        }
        """
      When the ActionIdempotenceInvariant laws are checked on random sequences of 0 to 16 actions
      Then every law holds:
        | law                                                      |
        | ActionIdempotenceInvariant.doubleApplicationEqualsSingle |

  # The badge is worked out from the unread messages, so the two can't differ and the rule forbids nothing.
  Rule: A rule that nothing can break is only found by asking for it

    Scenario: The check on sequences passes it
      Given the type:
        """swift
        struct BadgeMatchesInbox: ConservationInvariant {
            struct State {
                var unread = 0
                var badge: Int { unread }
            }

            enum Action: CaseIterable {
                case receive, readAll
            }

            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { state, action in
                switch action {
                case .receive: State(unread: state.unread + 1)
                case .readAll: State()
                }
            }

            static func invariantHolds(in state: State) -> Bool {
                state.badge == state.unread
            }
        }
        """
      When the InteractionInvariant laws are checked on every sequence of up to 4 actions
      Then every law holds in every case there is:
        | law                                              | cases |
        | InteractionInvariant.invariantHoldsAfterEachStep | 31    |

    Scenario: The check on any state reports it, without throwing
      Given the type:
        """swift
        struct BadgeMatchesInbox: ConservationInvariant {
            struct State {
                var unread = 0
                var badge: Int { unread }
            }

            enum Action: CaseIterable {
                case receive, readAll
            }

            static let initialState = State()

            static let reducer: @Sendable (State, Action) -> State = { state, action in
                switch action {
                case .receive: State(unread: state.unread + 1)
                case .readAll: State()
                }
            }

            static func invariantHolds(in state: State) -> Bool {
                state.badge == state.unread
            }
        }
        """
      And values made from random numbers from 0 to 20
      When the invariant is checked on any state, reachable or not
      Then the check throws nothing
      And the counterexample to "InteractionInvariant.isFalsifiable" mentions "it forbids nothing"

  # A macro sees only the declaration it is attached to. The members are left out here: it doesn't look at them.
  Rule: @InteractionInvariantTests writes the test

    Scenario: For a rule about the state
      When @InteractionInvariantTests is attached to:
        """swift
        struct OneSheetAtATime: CardinalityInvariant {}
        """
      Then the macro writes this test:
        """swift
        struct OneSheetAtATimeInteractionInvariantTests {
            @Test func cardinalityInvariant_OneSheetAtATime() async throws {
                try await checkInteractionInvariantPropertyLaws(
                    for: OneSheetAtATime.self,
                    initialState: OneSheetAtATime.initialState,
                    reducer: OneSheetAtATime.reducer
                )
            }
        }
        """

    Scenario: For a type whose declaration names no invariant protocol
      When @InteractionInvariantTests is attached to:
        """swift
        struct OneSheetAtATime {}
        """
      Then the macro writes nothing, and says "Conformances declared via extensions outside the type's primary declaration aren't visible to the macro."

    # The idempotence check never looks at the rule about the state, so that rule goes untested, and nothing says so.
    # Should the macro write both checks?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/197
    @undecided
    Scenario: For a type that declares both, only the check of its idempotent actions
      When @InteractionInvariantTests is attached to:
        """swift
        struct InboxRules: CardinalityInvariant, ActionIdempotenceInvariant {}
        """
      Then the macro writes these law checks:
        | type       | check                      |
        | InboxRules | ActionIdempotenceInvariant |
