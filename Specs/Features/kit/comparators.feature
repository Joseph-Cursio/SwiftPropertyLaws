Feature: Checking a comparator you pass to `sorted(by:)`
  A comparator is a function such as `{ $0.price < $1.price }`. `sorted(by:)` trusts it to keep four laws, and can give
  a meaningless order when it breaks one. Two more checks ask whether it can leave a tie, and whether it treats equal
  values alike. Those two are Conventional: a failure is only a warning, unless enforcement is strict.

  Rule: A correct comparator keeps all four laws

    Scenario Outline: Sorting appointments <by> passes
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
        try await checkStrictWeakOrderingLaws(overEvery: Every.elements("appointment", in: Appointment.all)) {
            <comparator>
        }
        """
      Then each law's result is:
        | law                                            | result | covered    |
        | StrictWeakOrdering.irreflexivity               | passes | 9 of 9     |
        | StrictWeakOrdering.asymmetry                   | passes | 81 of 81   |
        | StrictWeakOrdering.transitivity                | passes | 729 of 729 |
        | StrictWeakOrdering.incomparabilityTransitivity | passes | 729 of 729 |

      Examples:
        | by                                  | comparator                            |
        | by day, then hour                   | ($0.day, $0.hour) < ($1.day, $1.hour) |
        | by day only, though some are tied   | $0.day < $1.day                       |

  Rule: Each common mistake breaks a law, and the failure shows the values

    Scenario: Writing <= for < puts a value before itself
      When this check runs:
        """swift
        try await checkStrictWeakOrderingLaws(overEvery: Every.elements("price", in: 0 ..< 5)) { $0 <= $1 }
        """
      Then the check throws, naming these laws:
        | law                              | tier   |
        | StrictWeakOrdering.irreflexivity | Strict |
        | StrictWeakOrdering.asymmetry     | Strict |
      And the counterexample to "StrictWeakOrdering.irreflexivity" is "price=0 — x = 0; compare(x, x) is true, so x sorts before itself"

    Scenario: Treating close prices as tied makes ties that don't add up
      When this check runs:
        """swift
        try await checkStrictWeakOrderingLaws(overEvery: Every.elements("price", in: 0 ..< 5)) { $1 - $0 > 1 }
        """
      Then the check throws, naming these laws:
        | law                                            | tier   |
        | StrictWeakOrdering.incomparabilityTransitivity | Strict |
      And the counterexample to "StrictWeakOrdering.incomparabilityTransitivity" mentions "x = 0, y = 1, z = 2; x and y are equivalent and y and z are equivalent, but x and z are not"

    Scenario: Going round in a circle, as in rock, paper, scissors, has no first place
      When this check runs:
        """swift
        try await checkStrictWeakOrderingLaws(overEvery: Every.elements("hand", in: 0 ..< 3)) { ($0 + 1) % 3 == $1 }
        """
      Then the check throws, naming these laws:
        | law                             | tier   |
        | StrictWeakOrdering.transitivity | Strict |
      And the counterexample to "StrictWeakOrdering.transitivity" mentions "x = 0, y = 1, z = 2; x < y and y < z but not x < z"

  Rule: checkComparatorDiscriminates asks whether two different values can tie

    `sorted(by:)` leaves tied values in the order they came in. So a list sorted from a `Set` can come out differently on
    each run, unless no two values tie. It is a check of its own because many comparators mean to have ties.

    Scenario: Sorting by day only leaves two appointments of one day tied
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
        try await checkComparatorDiscriminates(
            overEvery: Every.elements("appointment", in: Appointment.all),
            by: { $0.day < $1.day },
            distinct: { $0 != $1 }
        )
        """
      Then the check throws nothing
      And each law's result is:
        | law                               | tier         | result | covered |
        | StrictWeakOrdering.discrimination | Conventional | fails  | 2 of 81 |
      And the counterexample to "StrictWeakOrdering.discrimination" mentions "x = Appointment(day: 1, hour: 9), y = Appointment(day: 1, hour: 10); the two are distinct and neither orders before the other"

    Scenario: Sorting by day, then hour, leaves none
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
        try await checkComparatorDiscriminates(
            overEvery: Every.elements("appointment", in: Appointment.all),
            by: { ($0.day, $0.hour) < ($1.day, $1.hour) },
            distinct: { $0 != $1 }
        )
        """
      Then each law's result is:
        | law                               | result | covered  | applied |
        | StrictWeakOrdering.discrimination | passes | 81 of 81 | 72      |

  Rule: checkComparatorIsCongruent asks whether equal values are sorted alike

    Scenario: A comparator that reads something `==` ignores is warned about
      Given the type:
        """swift
        struct Contact: Equatable {
            let email: String
            let addedOn: Int

            static let all = [
                Self(email: "ana@example.com", addedOn: 1),
                Self(email: "ben@example.com", addedOn: 2),
                Self(email: "ana@example.com", addedOn: 3),
            ]

            static func == (left: Self, right: Self) -> Bool {
                left.email == right.email
            }
        }
        """
      When this check runs:
        """swift
        try await checkComparatorIsCongruent(overEvery: Every.elements("contact", in: Contact.all)) {
            $0.addedOn < $1.addedOn
        }
        """
      Then the check throws nothing
      And each law's result is:
        | law                           | tier         | result | covered |
        | StrictWeakOrdering.congruence | Conventional | fails  | 7 of 27 |
      And the counterexample to "StrictWeakOrdering.congruence" mentions 'x = Contact(email: "ana@example.com", addedOn: 1), y = Contact(email: "ana@example.com", addedOn: 3), probe = Contact(email: "ana@example.com", addedOn: 1); x == y but they compare differently against the probe'

  Rule: A law that never met its condition is reported, not passed

    Scenario: A generator that makes one value can't show a tie between two
      When this check runs:
        """swift
        try await checkComparatorDiscriminates(over: Gen.always(42), by: <, distinct: !=)
        """
      Then the check throws nothing
      And each law's result is:
        | law                               | tier         | result | covered |
        | StrictWeakOrdering.discrimination | Conventional | fails  | unknown |
      And the counterexample to "StrictWeakOrdering.discrimination" is "vacuous: across 1000 trials the generator never produced two distinct values, so this law was never applied and its pass means nothing. Widen the generator, or narrow the domain so the case is reachable."

    # The law is marked as an intended violation, which the README says never throws, whatever the enforcement.
    # It throws, because the report of a law that never applied is written after the mark has been looked at.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/174
    @wip
    Scenario: A law that can't apply yet can be marked as intended
      When this check runs:
        """swift
        try await checkComparatorDiscriminates(
            overEvery: Every.elements("price", in: [42]),
            by: <,
            distinct: { $0 != $1 },
            options: LawCheckOptions(enforcement: .strict, suppressions: [
                .intentionalViolation(.strictWeakOrdering(.discrimination), reason: "only one price so far"),
            ])
        )
        """
      Then the check throws nothing
      And each law's result is:
        | law                               | result            |
        | StrictWeakOrdering.discrimination | fails as expected |

    # Unpaid before paid is correct. Transitivity needs three values in a row, which two can't give, so the kit warns, and
    # throws under strict enforcement. "Widen the carrier" is advice nobody can take here. Should this pass?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/177
    @undecided
    Scenario: A correct comparator of two values is warned about
      When this check runs:
        """swift
        let states = Every.elements("isPaid", in: [false, true])
        return try await checkStrictWeakOrderingLaws(overEvery: states) { !$0 && $1 }
        """
      Then the check throws nothing
      And each law's result is:
        | law                                            | tier         | result | covered |
        | StrictWeakOrdering.irreflexivity               | Strict       | passes | 2 of 2  |
        | StrictWeakOrdering.asymmetry                   | Strict       | passes | 4 of 4  |
        | StrictWeakOrdering.transitivity                | Conventional | fails  | 8 of 8  |
        | StrictWeakOrdering.incomparabilityTransitivity | Strict       | passes | 8 of 8  |
      And the counterexample to "StrictWeakOrdering.transitivity" is "vacuous: none of the 8 cases walked contains a chain x < y < z, so this law was never applied and its pass means nothing. The walk was complete, so this is a property of the carrier rather than of sampling — widen the carrier; no budget will help."
