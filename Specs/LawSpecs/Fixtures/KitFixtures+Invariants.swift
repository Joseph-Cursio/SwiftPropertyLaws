import PropertyLawKit

// swiftlint:disable unused_declaration - the scenarios show these types and SequenceCheck runs them

struct OpensWhenClosed: StatefulGuard {
    func wouldAllow(_ next: OneSheetAtATime.Action, given history: [OneSheetAtATime.Action]) -> Bool {
        next == .close || (history.last ?? .close) == .close
    }
}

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

/// The types of the feature about interaction invariants.
extension KitFixtures {
    static let forInvariants = [
        KitFixture("OneSheetAtATime", checks: [:]),
        KitFixture("OpensWhenClosed", checks: [:]),
        KitFixture("LastSheetWins", checks: [:]),
        KitFixture("SelectedTabIsOpen", checks: [:]),
        KitFixture("SpinnerMeansLoading", checks: [:]),
        KitFixture("BadgeMatchesInbox", checks: [
            "falsifiability": .falsifiability(of: BadgeMatchesInbox.self) { BadgeMatchesInbox.State(unread: $0) },
        ]),
        KitFixture("ShowingAFilterTwice", checks: [:]),
        KitFixture("LoadingMoreTwice", checks: [:]),
        KitFixture("NothingIsIdempotent", checks: [:]),
        KitFixture("UploadStaysUnderLimit", checks: [:]),
    ]
}

// swiftlint:enable unused_declaration
