Feature: What the discovery command prints
  `swift package propertylawcheck discover --target Demo` writes a file of law checks for the target `Demo`. It prints a
  summary on standard output, and advice on standard error when asked. What goes in the file has features of its own.

  Rule: The summary says what was found

    Scenario: The file written, the source files read, and the types they hold
      Paths are shown from the package's folder here. The command prints the default one in full.

      Given the source file "Price.swift":
        """swift
        struct Price: Equatable {
          let cents: Int
        }
        """
      And the source file "Order.swift":
        """swift
        struct Order: Hashable {
          let number: Int
          let customer: String
        }
        """
      Then discovery prints this summary:
        """
        PropertyLawDiscoveryTool: wrote Tests/DemoTests/PropertyLawTests.generated.swift
          target: Demo
          source files scanned: 2
          types detected: 2
        """

    Scenario: It names each type that gets no suite, and says why
      Given the source file:
        """swift
        public struct Price: Hashable {
          let cents: Int
        }

        private struct Draft: Equatable {
          let text: String
        }
        """
      Then discovery prints this summary:
        """
        PropertyLawDiscoveryTool: wrote Tests/DemoTests/PropertyLawTests.generated.swift
          target: Demo
          source files scanned: 1
          types detected: 0
          detected but skipped, no suite emitted (2):
            - Draft: declared `private` — not nameable from another file
            - Price: `public` without a `Sendable` conformance — the law entry points require one
        """

    Scenario: It names each type whose checks need a `gen()` written by hand, under a count for each cause
      With more than 25 such types it prints only the counts.

      Given the source file:
        """swift
        struct Page: Equatable {
          let number: Int
          let image: CGImage
        }

        struct Percentage: Equatable {
          let value: Int
          init?(_ value: Int) {
            guard (0...100).contains(value) else { return nil }
            self.value = value
          }
        }
        """
      Then discovery prints this summary:
        """
        PropertyLawDiscoveryTool: wrote Tests/DemoTests/PropertyLawTests.generated.swift
          target: Demo
          source files scanned: 1
          types detected: 2
          types needing manual gen() (2):
            [1] unsupported member type (nested/custom)
            [1] user-defined init
              - Page
              - Percentage
        """

    # `Router` conforms to nothing, so no check is written for it, and a `gen()` would never be called. `Limits` can't
    # even have a value. Listing them hides the types that do need one.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/155
    @wip
    Scenario: A type that gets no check needs no `gen()`
      Given the source file:
        """swift
        struct Page: Equatable {
          let number: Int
          let image: CGImage
        }

        struct Router {
          let handler: () -> Void
        }

        enum Limits {
          static let maximumItems = 100
        }
        """
      Then discovery writes these checks:
        | type | checks    |
        | Page | Equatable |
      And the summary lists these types as needing a `gen()`:
        | type |
        | Page |

    # Nothing is left of the marker of a type that has been renamed or removed, but it is counted as preserved.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/156
    @wip
    Scenario: Only the suppression markers still in the file are counted as preserved
      Given the source file:
        """swift
        struct Price: Equatable {
          let cents: Int
        }
        """
      And a generated file from before, with these lines:
        """swift
        // property-law-suppress: equatable_Price
        // property-law-suppress: equatable_Cost
        """
      Then the generated file still has these suppression markers:
        | marker          |
        | equatable_Price |
      And the summary has the line "suppressions preserved: 1"

  Rule: Advice is printed only on request, on standard error

    Scenario: `--advisory` prints missing conformances, then round trips, and changes nothing in the file
      Given the source file:
        """swift
        struct Price {
          let cents: Int
          static func == (first: Price, second: Price) -> Bool { first.cents == second.cents }
        }

        enum PriceCoder {
          static func encode(_ price: Price) -> String { String(price.cents) }
          static func decode(_ text: String) -> Price { Price(cents: Int(text) ?? 0) }
        }

        struct Order: Hashable {
          let number: Int
        }
        """
      When discovery runs with "--advisory"
      Then discovery prints this advice:
        """
        PropertyLawDiscoveryTool: 1 advisory suggestion(s):
          note: Price defines `static func ==` but does not declare Equatable.
                Consider conforming and running checkEquatablePropertyLaws to verify the laws hold.
                confidence: high
        PropertyLawDiscoveryTool: 1 round-trip pair candidate(s):
          note: PriceCoder.encode(_:) and PriceCoder.decode(_:) form a round-trip pair candidate.
                Consider writing a property that asserts decode(encode(x)) == x for all x.
                confidence: high
                evidence: signature inverse (Price → String, String → Price) + name pair (encode/decode)
        """
      And the generated file is the one it writes without "--advisory"

    Scenario: With nothing to advise, standard error stays empty
      Given the source file:
        """swift
        struct Price: Equatable {
          let cents: Int
        }
        """
      When discovery runs with "--advisory --advisory-min low"
      Then discovery prints no advice

    # `--advisory-min` sets the level for `--advisory`. Alone it gives no advice, and nothing says so: it looks as if
    # there was nothing to advise. Should the level turn the advice on, or be refused?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/160
    @undecided
    Scenario: A level without `--advisory` does nothing
      Given the source file:
        """swift
        struct Price {
          let cents: Int
          static func == (first: Price, second: Price) -> Bool { first.cents == second.cents }
        }
        """
      When discovery runs with "--advisory-min low"
      Then discovery prints no advice

  Rule: `--scaffold-out` starts the `gen()` functions that are left to write

    Scenario: The stubs go in a file of their own, with a placeholder for each part to fill in
      Given the source file:
        """swift
        struct Page: Equatable {
          let number: Int
          let image: CGImage
        }
        """
      When discovery runs with "--scaffold-out Scaffolds/Gen.swift"
      Then the summary has the line "scaffolds written: Scaffolds/Gen.swift"
      And the file "Scaffolds/Gen.swift" is:
        """
        // SCAFFOLDED GENERATORS — review, complete each <#...#> placeholder,
        // then move these into your test target (the types must be in scope).
        //
        // 1 type(s) partially derived — the rest needs your domain knowledge.

        import PropertyLawKit
        import Foundation

        extension Page {
            // Scaffolded — fill the <#...#> placeholder(s) to enable property-based testing.
            static func gen() -> Generator<Page, some SendableSequenceType> {
                zip(Gen<Int>.int(), <#Generator<CGImage>#>)
                .map { Page(number: $0.0, image: $0.1) }
            }
        }
        """

    Scenario: No file is written when every type has a generator
      Given the source file:
        """swift
        struct Price: Equatable {
          let cents: Int
        }
        """
      When discovery runs with "--scaffold-out Scaffolds/Gen.swift"
      Then the summary has the line "scaffolds: none (no partially-derivable types)"
      And there is no file "Scaffolds/Gen.swift"

  Rule: A command it can't read stops with an error that names the mistake

    # The message about a wrong level reaches the reader inside a crash of the tool.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/162
    Scenario Outline: The mistake is <mistake>
      When the command is "<command>"
      Then it stops with the error "<error>"

      Examples:
        | mistake                             | command                                                                | error                                                                            |
        | no subcommand                       | propertylawcheck                                                       | missing subcommand. Try: swift package propertylawcheck discover --target <name> |
        | a flag it doesn't know              | propertylawcheck discover --target Demo --advice                       | unknown argument: --advice                                                       |
        | a level that isn't one              | propertylawcheck discover --target Demo --advisory --advisory-min most | invalid value 'most' for --advisory-min; allowed: low \| medium \| high          |
        | a flag only the plugin may use      | propertylawcheck discover --target Demo --source-files Price.swift     | unknown argument: --source-files                                                 |

    # `--output` is there, and it is optional: what is missing is the path after it.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/157
    @wip
    Scenario: The mistake is a flag without its value
      When the command is "propertylawcheck discover --target Demo --output"
      Then it stops with the error "missing value for --output"

    # The tool behind the command has a usage text, which even shows this command. The command never prints it.
    # Should it?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/161
    @undecided
    Scenario: It has no `--help`
      When the command is "propertylawcheck discover --help"
      Then it stops with the error "unknown argument: --help"
