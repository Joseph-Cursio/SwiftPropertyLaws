Feature: Checking a set of laws once for each value in a list
  Some mistakes belong to one particular collection, not to what is done with it: a playlist that miscounts only when it
  has seven tracks. `checkEveryCarrier` runs a set of laws once for each value in a list, in order. The
  kit calls each of those values a carrier.

  Rule: The laws run on each carrier in turn, until one fails

    Scenario: The first carrier that breaks a law is named
      Given the type:
        """swift
        struct Playlist: Collection {
            let length: Int

            var startIndex: Int { 0 }
            var endIndex: Int { length }
            var count: Int { length == 7 ? 6 : length }

            subscript(position: Int) -> String { "Track \(position)" }
            func index(after position: Int) -> Int { position + 1 }
        }
        """
      When this check runs:
        """swift
        let playlists = Every.elements("playlist", in: (0 ... 10).map { Playlist(length: $0) })
        return try await checkEveryCarrier(of: playlists) { playlist, options in
            try await checkCollectionPropertyLaws(using: Gen.always(playlist), options: options, laws: .ownOnly)
        }
        """
      Then the check throws, naming these laws:
        | law                         | tier   |
        | Collection.countConsistency | Strict |
      And each law's result is:
        | law                         | result | covered |
        | Collection.countConsistency | fails  | 8 of 11 |
      And the counterexample to "Collection.countConsistency" mentions "playlist=Playlist(length: 7) — "

    Scenario: Each carrier gets a small budget of its own, and the trials add up
      Given the type:
        """swift
        struct Playlist: Collection {
            let length: Int

            var startIndex: Int { 0 }
            var endIndex: Int { length }
            var count: Int { length == 7 ? 6 : length }

            subscript(position: Int) -> String { "Track \(position)" }
            func index(after position: Int) -> Int { position + 1 }
        }
        """
      When this check runs:
        """swift
        let playlists = Every.elements("playlist", in: (0 ... 4).map { Playlist(length: $0) })
        return try await checkEveryCarrier(of: playlists, perCarrier: .custom(trials: 5)) { playlist, options in
            try await checkCollectionPropertyLaws(using: Gen.always(playlist), options: options, laws: .ownOnly)
        }
        """
      Then each law's result is:
        | law                         | result | trials | covered |
        | Collection.countConsistency | passes | 25     | 5 of 5  |
        | Collection.indexValidity    | passes | 25     | 5 of 5  |
        | Collection.nonMutation      | passes | 25     | 5 of 5  |

    # Hashable.distribution fails when it sees a single value, but it is Heuristic, so it only warns.
    # Ben and Cy are never checked, and only the result says so. Should a law that only warns stop the walk?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/176
    @undecided
    Scenario: A law that only warns stops the check too
      When this check runs:
        """swift
        let customers = Every.elements("customer", in: ["Ana", "Ben", "Cy"])
        return try await checkEveryCarrier(of: customers) { customer, options in
            try await checkHashablePropertyLaws(using: Gen.always(customer), options: options, laws: .ownOnly)
        }
        """
      Then the check throws nothing
      And each law's result is:
        | law                             | tier         | result | covered |
        | Hashable.equalityConsistency    | Strict       | passes | 1 of 3  |
        | Hashable.stabilityWithinProcess | Conventional | passes | 1 of 3  |
        | Hashable.distribution           | Heuristic    | fails  | 1 of 3  |

  Rule: A set of laws that can't run is an error, not a pass

    Scenario: The error names the carrier
      When this check runs:
        """swift
        let customers = Every.elements("customer", in: ["Ana", "Ben", "Cy"])
        return try await checkEveryCarrier(of: customers) { customer, options in
            if customer == "Ben" { throw DatabaseIsLocked() }
            return try await checkEquatablePropertyLaws(using: Gen.always(customer), options: options)
        }
        """
      Then the check stops with the error "checkEveryCarrier: the suite threw for carrier customer=Ben: DatabaseIsLocked()"

  Rule: What is reported is what happened to the carrier that failed

    # Two places can't show three in a row, so transitivity was never tested, and the kit only warns about that.
    # It throws here because the queue of three came first, and its tier, Strict, is kept. In the order [2, 3] it warns.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/173
    @wip
    Scenario: A failure that only warns for one carrier doesn't throw because of an earlier one
      When this check runs:
        """swift
        try await checkEveryCarrier(of: Every.elements("queue length", in: [3, 2])) { length, options in
            let places = Every.elements("place", in: 0 ..< length)
            return try await checkStrictWeakOrderingLaws(overEvery: places, by: <, options: options)
        }
        """
      Then the check throws nothing

    # It says "passes", because the first calendar did. The README promises that a suppression shows in the report.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/173
    @wip
    Scenario: A failure marked as intended is still reported when an earlier carrier passed
      Given the type:
        """swift
        struct Appointment: Equatable {
            let day: Int
            let hour: Int

            static let all = (1 ... 3).flatMap { day in
                (9 ... 11).map { Self(day: day, hour: $0) }
            }
        }
        """
      When this check runs:
        """swift
        let tiesAreIntended = LawCheckOptions(suppressions: [
            .intentionalViolation(.strictWeakOrdering(.discrimination), reason: "ties are intended"),
        ])
        let calendars = Every.elements("calendar", in: [
            [Appointment(day: 1, hour: 9), Appointment(day: 2, hour: 9)],
            [Appointment(day: 1, hour: 9), Appointment(day: 1, hour: 10)],
        ])
        return try await checkEveryCarrier(of: calendars, options: tiesAreIntended) { calendar, options in
            try await checkComparatorDiscriminates(
                overEvery: Every.elements("appointment", in: calendar),
                by: { $0.day < $1.day },
                distinct: { $0 != $1 },
                options: options
            )
        }
        """
      Then each law's result is:
        | law                               | result            | covered |
        | StrictWeakOrdering.discrimination | fails as expected | 2 of 2  |
