Feature: Checking a law on every case of a small space
  A generator draws values at random and can't say what it missed. `Every` lists the cases instead, smallest first, so
  a check can try them all, stop at the smallest one that breaks the law, and say how much it covered. A space too big
  for that can be sampled.

  Rule: The cases come smallest first, in the same order every time

    Scenario: Ranges come shortest first, starting with the empty ones
      Given the space:
        """swift
        Every.ranges("dates", upTo: 2)
        """
      Then its cases are, in order:
        | case        |
        | dates=0..<0 |
        | dates=1..<1 |
        | dates=2..<2 |
        | dates=0..<1 |
        | dates=1..<2 |
        | dates=0..<2 |

    Scenario: A list keeps the order you give it
      Given the space:
        """swift
        Every.elements("size", in: ["M", "S", "L"])
        """
      Then its cases are, in order:
        | case   |
        | size=M |
        | size=S |
        | size=L |

    Scenario: A list whose items have a size is put in order of size, and ties stay as given
      Given the space:
        """swift
        Every.elements("fruit", in: ["cherry", "plum", "fig", "pear"]) { $0.count }
        """
      Then its cases are, in order:
        | case         |
        | fruit=fig    |
        | fruit=plum   |
        | fruit=pear   |
        | fruit=cherry |

    Scenario: Pairs from two spaces come in order of their sizes added together
      Given the space:
        """swift
        Every.product(Every.ranges("dates", upTo: 1), Every.subsets("extras", of: 1))
        """
      Then its cases are, in order:
        | case                     |
        | dates=0..<0 / extras=[]  |
        | dates=1..<1 / extras=[]  |
        | dates=0..<0 / extras=[0] |
        | dates=1..<1 / extras=[0] |
        | dates=0..<1 / extras=[]  |
        | dates=0..<1 / extras=[0] |

  Rule: Checking every case finds the smallest failure, or says that there is none

    Scenario: The check stops at the first case that breaks the law, which is the smallest
      When this check runs:
        """swift
        try await checkEveryCase(
            of: Every.subsets("basket", of: 10), law: "Basket.fitsTheBox"
        ) { basket in basket.count < 3 }
        """
      Then the failure reads:
        """
        ✗ Basket.fitsTheBox  [Strict, failed at case 57 of 1024]
          Counterexample: basket=[0, 1, 2]
          Deterministic walk — replays from the space, not a seed.
          (Empirical evidence, not a proof.)
        """

    Scenario Outline: A law that holds is reported with how much of the space was tried: <space>
      When this check runs:
        """swift
        try await checkEveryCase(
            of: <space>, law: "Basket.fitsTheBox"
        ) { basket in basket.count < 7 }
        """
      Then each law's result is:
        | law               | result | covered   |
        | Basket.fitsTheBox | passes | <covered> |

      Examples:
        | space                                       | covered     |
        | Every.subsets("basket", of: 6)              | 64 of 64    |
        | Every.subsets("basket", of: 10).prefix(100) | 100 of 1024 |

    Scenario: The trial budget doesn't cut the check short
      When this check runs:
        """swift
        try await checkEveryCase(
            of: Every.elements("quantity", in: 1 ... 64),
            law: "Order.hasAPrice",
            options: LawCheckOptions(budget: .custom(trials: 5))
        ) { quantity in quantity > 0 }
        """
      Then each law's result is:
        | law             | result | covered  |
        | Order.hasAPrice | passes | 64 of 64 |

    # Two of the three moves are kept, and there are 13 sequences of up to two of the three. It says "7 of 7".
    # `prefix` promises that a shortened space never claims to be whole, and Every.product keeps that promise.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/171
    @wip
    Scenario: Sequences of items from a shortened list are not reported as the whole space
      When this check runs:
        """swift
        let moves = Every.elements("move", in: ["add", "remove", "undo"]).prefix(2)
        return try await checkEveryCase(
            of: Every.sequences("moves", of: moves, upTo: 2), law: "Cart.staysValid"
        ) { moves in moves.count < 3 }
        """
      Then each law's result is:
        | law             | result | covered |
        | Cart.staysValid | passes | 7 of 13 |

    # A list that is empty by mistake passes, even for a law that can't hold. A budget of 0 trials fails instead,
    # because a check that tried nothing must not look like a pass. Should this fail too?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/175
    @undecided
    Scenario: A space with no cases passes
      When this check runs:
        """swift
        let orders: [Int] = []
        return try await checkEveryCase(
            of: Every.elements("order", in: orders), law: "Order.hasAPrice"
        ) { _ in false }
        """
      Then each law's result is:
        | law             | result | covered |
        | Order.hasAPrice | passes | 0 of 0  |

  Rule: Sampling a space draws from it at random, and still reports a small failure

    Scenario: A failure is made smaller before it is reported
      When this check runs:
        """swift
        try await checkSampledCases(
            of: Every.elements("quantity", in: 0 ..< 1_000_000),
            law: "Order.fitsTheBox",
            options: LawCheckOptions(seed: seed)
        ) { quantity in quantity < 10 }
        """
      Then the counterexample to "Order.fitsTheBox" is "quantity=10 — 10"

    Scenario: A case drawn twice counts once
      When this check runs:
        """swift
        try await checkSampledCases(
            of: Every.subsets("basket", of: 4),
            law: "Basket.fitsTheBox",
            options: LawCheckOptions(budget: .custom(trials: 500), seed: seed)
        ) { basket in basket.count < 5 }
        """
      Then each law's result is:
        | law               | result | trials | covered  |
        | Basket.fitsTheBox | passes | 500    | 16 of 16 |

    # It says "Deterministic walk — replays from the space, not a seed", though the cases were drawn at random.
    # The PRD (§4.6) keeps that line for a check that tries every case, and has a random one print its seed.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/172
    @wip
    Scenario: A failure found by sampling says which seed finds it again
      When this check runs:
        """swift
        try await checkSampledCases(
            of: Every.elements("quantity", in: 0 ..< 1_000_000),
            law: "Order.fitsTheBox",
            options: LawCheckOptions(seed: seed)
        ) { quantity in quantity < 10 }
        """
      Then the failure gives the seed to replay it with
