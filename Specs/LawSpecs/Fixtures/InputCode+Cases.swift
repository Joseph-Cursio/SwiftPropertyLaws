import PropertyLawKit

extension InputCode {
    static let walks: [Check] = [
        ShownCode {
            try await checkEveryCase(
                of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
            ) { basket in basket.count < 3 }
        },
        ShownCode {
            try await checkEveryCase(
                of: Every.subsets("basket", of: 6), law: "Basket.fitsTheBox"
            ) { basket in basket.count < 7 }
        },
        ShownCode {
            try await checkEveryCase(
                of: Every.subsets("basket", of: 10).prefix(100), law: "Basket.fitsTheBox"
            ) { basket in basket.count < 7 }
        },
        ShownCode {
            try await checkEveryCase(
                of: Every.elements("quantity", in: 1 ... 64),
                law: "Order.hasAPrice",
                options: LawCheckOptions(budget: .custom(trials: 5))
            ) { quantity in quantity > 0 }
        },
        ShownCode {
            let moves = Every.elements("move", in: ["add", "remove", "undo"]).prefix(2)
            return try await checkEveryCase(
                of: Every.sequences("moves", of: moves, upTo: 2), law: "Cart.staysValid"
            ) { moves in moves.count < 3 }
        },
        ShownCode {
            let orders: [Int] = []
            return try await checkEveryCase(
                of: Every.elements("order", in: orders), law: "Order.hasAPrice"
            ) { _ in false }
        },
    ]

    static let samples: [Check] = [
        ShownCode {
            try await checkSampledCases(
                of: Every.elements("quantity", in: 0 ..< 1_000_000),
                law: "Order.fitsTheBox",
                options: LawCheckOptions(seed: seed)
            ) { quantity in quantity < 10 }
        },
        ShownCode {
            try await checkSampledCases(
                of: Every.subsets("basket", of: 4),
                law: "Basket.fitsTheBox",
                options: LawCheckOptions(budget: .custom(trials: 500), seed: seed)
            ) { basket in basket.count < 5 }
        },
    ]
}
