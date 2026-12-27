import PropertyLawKit

/// The checks on sequences, by the type they check.
extension SequenceCheck {
    static let all = forInvariants + forIdempotence + forCopies

    private static let forInvariants = [
        invariant(
            OneSheetAtATime.self,
            from: OneSheetAtATime.initialState,
            reducer: OneSheetAtATime.reducer,
            guards: ["OpensWhenClosed": OpensWhenClosed()]
        ),
        invariant(LastSheetWins.self, from: LastSheetWins.initialState, reducer: LastSheetWins.reducer),
        invariant(SelectedTabIsOpen.self, from: SelectedTabIsOpen.initialState, reducer: SelectedTabIsOpen.reducer),
        invariant(
            SpinnerMeansLoading.self,
            from: SpinnerMeansLoading.initialState,
            reducer: SpinnerMeansLoading.reducer
        ),
        invariant(BadgeMatchesInbox.self, from: BadgeMatchesInbox.initialState, reducer: BadgeMatchesInbox.reducer),
        // The kit has no walk for an async reducer.
        changes(of: UploadStaysUnderLimit.self, "InteractionInvariant") { length, options in
            try await checkInteractionInvariantPropertyLaws(
                for: UploadStaysUnderLimit.self,
                initialState: UploadStaysUnderLimit.initialState,
                reducer: UploadStaysUnderLimit.reducer,
                length: length,
                options: options
            )
        },
    ]

    private static let forIdempotence = [
        idempotence(
            ShowingAFilterTwice.self,
            from: ShowingAFilterTwice.initialState,
            reducer: ShowingAFilterTwice.reducer
        ),
        idempotence(LoadingMoreTwice.self, from: LoadingMoreTwice.initialState, reducer: LoadingMoreTwice.reducer),
        idempotence(
            NothingIsIdempotent.self,
            from: NothingIsIdempotent.initialState,
            reducer: NothingIsIdempotent.reducer
        ),
    ]

    private static let forCopies = [
        valueSemantic(PlayQueue.self),
        valueSemantic(SketchPad.self),
        valueSemantic(TicketMachine.self),
        valueSemantic(LazyNotebook.self),
        valueSemantic(SignedNote.self),
        valueSemantic(NumberedReceipt.self),
        defensiveCopy(CopiedPlaylist.self),
        defensiveCopy(SamePlaylist.self),
        defensiveCopy(ShallowPlaylist.self),
        defensiveCopy(LazyPlaylist.self),
        defensiveCopy(EmptiedPlaylist.self),
        defensiveCopy(NumberedInvoice.self),
        defensiveCopy(SharedProbePlaylist.self),
        stableIdentity(MemberByID.self),
        stableIdentity(MemberByName.self),
    ]

    private static func valueSemantic<Value: ValueSemantic & Sendable>(_: Value.Type) -> Self
    where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
        changes(of: Value.self, "ValueSemantic") { length, options in
            try await checkValueSemanticPropertyLaws(for: Value.self, length: length, options: options)
        }
    }

    private static func defensiveCopy<Value: DefensiveCopy & Sendable>(_: Value.Type) -> Self
    where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
        changes(of: Value.self, "DefensiveCopy") { length, options in
            try await checkDefensiveCopyPropertyLaws(for: Value.self, length: length, options: options)
        }
    }

    private static func stableIdentity<Value: StableIdentity & Sendable>(_: Value.Type) -> Self
    where Value.Mutation.AllCases: Sendable & RandomAccessCollection {
        changes(of: Value.self, "StableIdentity") { length, options in
            try await checkStableIdentityPropertyLaws(for: Value.self, length: length, options: options)
        }
    }
}
