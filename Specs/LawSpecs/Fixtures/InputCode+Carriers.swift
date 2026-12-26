import PropertyBased
import PropertyLawKit

extension InputCode {
    static let carriers: [Check] = [
        ShownCode {
            let playlists = Every.elements("playlist", in: (0 ... 10).map { Playlist(length: $0) })
            return try await checkEveryCarrier(of: playlists) { playlist, options in
                try await checkCollectionPropertyLaws(using: Gen.always(playlist), options: options, laws: .ownOnly)
            }
        },
        ShownCode {
            let playlists = Every.elements("playlist", in: (0 ... 4).map { Playlist(length: $0) })
            return try await checkEveryCarrier(of: playlists, perCarrier: .custom(trials: 5)) { playlist, options in
                try await checkCollectionPropertyLaws(using: Gen.always(playlist), options: options, laws: .ownOnly)
            }
        },
        ShownCode {
            let customers = Every.elements("customer", in: ["Ana", "Ben", "Cy"])
            return try await checkEveryCarrier(of: customers) { customer, options in
                if customer == "Ben" { throw DatabaseIsLocked() }
                return try await checkEquatablePropertyLaws(using: Gen.always(customer), options: options)
            }
        },
        ShownCode {
            let aisles = Every.elements("aisle", in: [1, 2, 3])
            return try await checkEveryCarrier(of: aisles) { aisle, options in
                let places = Gen<Int>.int(in: 0 ... 1_000).map { WarehousePlace(aisle: aisle, shelf: $0) }
                return try await checkHashablePropertyLaws(using: places, options: options, laws: .ownOnly)
            }
        },
        ShownCode {
            try await checkEveryCarrier(of: Every.elements("queue length", in: [2, 3, 4])) { length, options in
                let places = Every.elements("place", in: 0 ..< length)
                return try await checkStrictWeakOrderingLaws(
                    overEvery: places,
                    by: { ($1 - $0 + 3) % 3 == 1 },
                    options: options
                )
            }
        },
        ShownCode {
            try await checkEveryCarrier(of: Every.elements("queue length", in: [3, 2])) { length, options in
                let places = Every.elements("place", in: 0 ..< length)
                return try await checkStrictWeakOrderingLaws(overEvery: places, by: <, options: options)
            }
        },
        ShownCode {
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
        },
    ]
}
