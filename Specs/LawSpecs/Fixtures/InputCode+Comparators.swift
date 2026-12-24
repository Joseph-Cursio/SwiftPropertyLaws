import PropertyBased
import PropertyLawKit

extension InputCode {
    static let comparators: [Check] = [
        ShownCode {
            try await checkStrictWeakOrderingLaws(overEvery: Every.elements("appointment", in: Appointment.all)) {
                ($0.day, $0.hour) < ($1.day, $1.hour)
            }
        },
        ShownCode {
            try await checkStrictWeakOrderingLaws(overEvery: Every.elements("appointment", in: Appointment.all)) {
                $0.day < $1.day
            }
        },
        ShownCode {
            try await checkStrictWeakOrderingLaws(overEvery: Every.elements("price", in: 0 ..< 5)) { $0 <= $1 }
        },
        ShownCode {
            try await checkStrictWeakOrderingLaws(overEvery: Every.elements("price", in: 0 ..< 5)) { $1 - $0 > 1 }
        },
        ShownCode {
            try await checkStrictWeakOrderingLaws(overEvery: Every.elements("hand", in: 0 ..< 3)) { ($0 + 1) % 3 == $1 }
        },
        ShownCode {
            try await checkComparatorDiscriminates(
                overEvery: Every.elements("appointment", in: Appointment.all),
                by: { $0.day < $1.day },
                distinct: { $0 != $1 }
            )
        },
        ShownCode {
            try await checkComparatorDiscriminates(
                overEvery: Every.elements("appointment", in: Appointment.all),
                by: { ($0.day, $0.hour) < ($1.day, $1.hour) },
                distinct: { $0 != $1 }
            )
        },
        ShownCode {
            try await checkComparatorIsCongruent(overEvery: Every.elements("contact", in: Contact.all)) {
                $0.addedOn < $1.addedOn
            }
        },
        ShownCode {
            try await checkComparatorDiscriminates(over: Gen.always(42), by: <, distinct: !=)
        },
        ShownCode {
            try await checkComparatorDiscriminates(overEvery: Every.elements("price", in: [42]), by: <, distinct: !=)
        },
        ShownCode {
            let states = Every.elements("isPaid", in: [false, true])
            return try await checkStrictWeakOrderingLaws(overEvery: states) { !$0 && $1 }
        },
        ShownCode {
            try await checkComparatorDiscriminates(
                overEvery: Every.elements("price", in: [42]),
                by: <,
                distinct: { $0 != $1 },
                options: LawCheckOptions(enforcement: .strict, suppressions: [
                    .intentionalViolation(.strictWeakOrdering(.discrimination), reason: "only one price so far"),
                ])
            )
        },
    ]
}
