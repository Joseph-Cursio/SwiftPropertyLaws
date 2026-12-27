Feature: What the sequence, collection and set laws catch
  A type that says it is a `Collection` promises that its count, its indices and its iterator agree. Each example is a
  type that breaks one promise, checked on its `samples`, with every law that reports it. The last rule is about correct
  types.

  Rule: An iterator must end and stay ended, and a sequence must not promise too much

    Scenario: An iterator that starts again after the end
      Given the type:
        """swift
        struct LaunchCountdown: Sequence, IteratorProtocol, Sampled {
            static let samples = [Self(remaining: 3)]

            var remaining: Int

            mutating func next() -> Int? {
                remaining -= 1
                return remaining == 0 ? nil : remaining
            }
        }
        """
      When the Sequence laws are checked
      Then the broken laws are:
        | law                                   | tier         | the check |
        | IteratorProtocol.terminationStability | Conventional | warns     |

    # An iterator that is still going after a million elements is taken for endless. `SequenceLawOptions.elementLimit`
    # changes that number.
    Scenario: An iterator that never ends
      Given the type:
        """swift
        struct TicketNumbers: Sequence, IteratorProtocol, Sampled {
            static let samples = [Self(last: 0)]

            var last: Int

            mutating func next() -> Int? {
                last += 1
                return last
            }
        }
        """
      And a budget of 2 trials
      When the Sequence laws are checked
      Then the broken laws are:
        | law                              | tier         | the check |
        | IteratorProtocol.singlePassYield | Conventional | warns     |

    Scenario: A sequence that promises more elements than it has
      Given the type:
        """swift
        struct GuestList: Sequence, Sampled {
            static let samples = [Self(names: ["Ana", "Ben"])]

            let names: [String]
            let underestimatedCount = 5

            func makeIterator() -> Array<String>.Iterator {
                names.makeIterator()
            }
        }
        """
      When the Sequence laws are checked
      Then the check throws, naming these laws:
        | law                                    | tier   |
        | Sequence.underestimatedCountLowerBound | Strict |

  Rule: The count, the indices and the iterator of a collection must agree

    Scenario: A count that is one too many
      Given the type:
        """swift
        struct SongList: Collection, Sampled {
            static let samples = [Self(songs: ["Intro", "Finale"])]

            let songs: [String]
            let startIndex = 0

            var endIndex: Int { songs.count }
            var count: Int { songs.count + 1 }

            func index(after index: Int) -> Int { index + 1 }

            subscript(position: Int) -> String { songs[position] }
        }
        """
      When the Collection laws are checked
      Then the broken laws are "Collection.countConsistency, Sequence.underestimatedCountLowerBound"

    Scenario: An iterator in another order than the indices
      Given the type:
        """swift
        struct ScoreRanking: Collection, Sampled {
            static let samples = [Self(scores: [10, 30])]

            let scores: [Int]
            let startIndex = 0

            var endIndex: Int { scores.count }

            func index(after index: Int) -> Int { index + 1 }

            subscript(position: Int) -> Int { scores[position] }

            func makeIterator() -> Array<Int>.Iterator {
                scores.sorted(by: >).makeIterator()
            }
        }
        """
      When the Collection laws are checked
      Then the broken laws are "Collection.indexValidity"

    Scenario: An index(before:) that doesn't move
      Given the type:
        """swift
        struct BookChapters: BidirectionalCollection, Sampled {
            static let samples = [Self(titles: ["Start", "End"])]

            let titles: [String]
            let startIndex = 0

            var endIndex: Int { titles.count }

            func index(after index: Int) -> Int { index + 1 }
            func index(before index: Int) -> Int { index }

            subscript(position: Int) -> String { titles[position] }
        }
        """
      When the BidirectionalCollection laws are checked
      Then the broken laws are "BidirectionalCollection.indexAfterBeforeRoundTrip, BidirectionalCollection.indexBeforeAfterRoundTrip, BidirectionalCollection.reverseTraversalConsistency"

    Scenario: An insert that ignores the position
      Given the type:
        """swift
        struct WaitingList: RangeReplaceableCollection, Sampled {
            static let samples = [Self(names: ["Ana", "Ben"])]

            var names: [String] = []

            var startIndex: Int { 0 }
            var endIndex: Int { names.count }

            func index(after index: Int) -> Int { index + 1 }

            subscript(position: Int) -> String { names[position] }

            mutating func replaceSubrange(_ range: Range<Int>, with others: some Collection<String>) {
                names.replaceSubrange(range, with: others)
            }

            mutating func insert(_ name: String, at _: Int) {
                names.append(name)
            }
        }
        """
      When the RangeReplaceableCollection laws are checked
      Then the broken laws are "RangeReplaceableCollection.removeAtInsertRoundTrip"

  Rule: A set's operations must agree with each other

    # `Set` does the rest of `SetAlgebra` for this type, in an extension that is not shown.
    Scenario: A formUnion that keeps only the common members
      Given the type:
        """swift
        struct ProductTags: SetAlgebra, Sampled {
            static let samples = [Self(names: ["new"]), Self(names: ["new", "sale"]), Self(names: ["gift"])]

            var names: Set<String> = []

            func union(_ other: Self) -> Self {
                Self(names: names.union(other.names))
            }

            mutating func formUnion(_ other: Self) {
                names.formIntersection(other.names)
            }
        }
        """
      When the SetAlgebra laws are checked
      Then the check throws, naming these laws:
        | law                              | tier   |
        | SetAlgebra.formUnionMatchesUnion | Strict |

  Rule: allCases must list every case once

    Scenario: A case listed twice
      Given the type:
        """swift
        enum SaleSeason: CaseIterable, Sampled {
            case spring, summer, autumn, winter

            static let allCases: [Self] = [.spring, .summer, .autumn, .winter, .winter]
            static let samples: [Self] = [.spring, .summer, .autumn, .winter]
        }
        """
      When the CaseIterable laws are checked
      Then the check throws, naming these laws:
        | law                      | tier   |
        | CaseIterable.exactlyOnce | Strict |

    # The check's documentation says it guards against an `allCases` that drops a case, but it only looks for one listed
    # twice. The values it is given, here `samples`, include the missing case, and are not used.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/186
    @wip
    Scenario: A case left out is reported
      Given the type:
        """swift
        enum SupportPlan: CaseIterable, Sampled {
            case free, team, business

            static let allCases: [Self] = [.free, .team]
            static let samples: [Self] = [.free, .team, .business]
        }
        """
      When the CaseIterable laws are checked
      Then the check throws, naming these laws:
        | law                      | tier   |
        | CaseIterable.exactlyOnce | Strict |

  Rule: A correct type should pass

    Scenario: A sequence of 10,000 elements passes
      Given the type:
        """swift
        struct PageNumbers: Sequence, Sampled {
            static let samples = [Self(pages: 10_000)]

            let pages: Int

            func makeIterator() -> ClosedRange<Int>.Iterator {
                (1 ... pages).makeIterator()
            }
        }
        """
      And a budget of 2 trials
      When the Sequence laws are checked
      Then no law is broken

    Scenario: A range of 150,000 numbers passes
      Given the value:
        """swift
        let customerNumbers = 0 ..< 150_000
        """
      And a budget of 2 trials
      When the Collection laws are checked on customerNumbers
      Then no law is broken

    # Taking out the "a" joins the return and the line feed into one character, so putting it back at the same position
    # gives another string. `String` is right: characters join.
    Scenario: A string whose characters can join passes
      Given the value:
        """swift
        let clipboardText = "\ra\n"
        """
      When the RangeReplaceableCollection laws are checked on clipboardText
      Then no law is broken

    # The laws compare elements with ==, and NaN is not equal to itself. The array is right. Should the kit compare
    # floating-point elements with `floatSameResult` by itself, or tell its users to pass it?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/189
    @undecided
    Scenario: An array of doubles with a NaN in it breaks four laws
      Given the value:
        """swift
        let sensorReadings: [Double] = [0, 1.5, .nan]
        """
      When the Collection laws are checked on sensorReadings
      Then the broken laws are:
        | law                               | tier         | the check |
        | Collection.indexValidity          | Strict       | throws    |
        | Collection.nonMutation            | Conventional | warns     |
        | Sequence.makeIteratorIndependence | Conventional | warns     |
        | Sequence.multiPassConsistency     | Conventional | warns     |

    Scenario: The same array passes when elementSameResult takes one NaN for another
      Given the value:
        """swift
        let sensorReadings: [Double] = [0, 1.5, .nan]
        """
      When the Collection laws are checked on sensorReadings with elementSameResult: floatSameResult
      Then no law is broken
