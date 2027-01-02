Feature: Why a type gets no generator
  Some types can't be made from their declaration alone, or not safely. Their test is still written, but it doesn't
  compile until you add a `static func gen()`: a test that passed on poor values would tell you nothing
  (docs/Protocols/SwiftPropertyLaws PRD.md, §5.7).

  # "Discovery" is the plugin and "the macro" is `@PropertyLawSuite`. The macro warns with the reason in full. Discovery
  # prints a summary that counts the types without a generator by the kind of reason.

  Rule: Without a generator, the test says what to add and doesn't compile

    Scenario: A property of a type from a library
      Given the source file:
        """swift
        import AppKit
        struct Theme: Equatable { let accent: NSColor }
        """
      Then the line for Theme that discovery and the macro both write is:
        """
        using: Theme.gen()  // TODO: no generator derived — supply `static func gen()` (this line will not compile)
        """
      And the macro's warning about Theme says "stored property `accent: NSColor` resolves to no generator"
      And discovery's summary says:
        """
        types needing manual gen() (1):
          [1] unsupported member type (nested/custom)
            - Theme
        """

    Scenario Outline: The macro's reason names the one type in <where> that stopped it
      Given the source file:
        """swift
        <declaration>
        """
      Then neither discovery nor the macro can make Theme
      And the macro's warning about Theme says "<reason>"

      Examples:
        | where                 | declaration                                                                              | reason                                                                                  |
        | a dictionary of lists | struct Theme: Equatable { let colors: [String: [NSColor]] }                              | `NSColor`, inside `[String: [NSColor]]`, is not a recognized stdlib type                |
        | an `init`             | struct Theme: Equatable { let id: Int; init(id: Int, accent: NSColor) { self.id = id } } | `init(id:accent:)` takes `accent: NSColor`, which resolves to no generator              |
        | an enum               | enum Theme: Equatable { case plain, tinted(NSColor) }                                    | case `tinted` has an associated value of type `NSColor`, which resolves to no generator |

    # The colon inside the parentheses is taken for a dictionary's, so the warning blames a type called `(low`.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/144
    @wip
    Scenario: The reason names a list's tuple whole
      Given the source file:
        """swift
        struct Bands: Equatable {
            let pairs: [(low: Int, high: Int)]
            static func == (left: Bands, right: Bands) -> Bool { left.pairs.elementsEqual(right.pairs, by: ==) }
        }
        """
      Then the macro's warning about Bands says "`(low: Int, high: Int)`, inside `[(low: Int, high: Int)]`,"

    Scenario: A property written without its type, whose value doesn't show it
      Given the source file:
        """swift
        struct Visit: Equatable {
            let page: Int
            var token = makeToken()
        }
        func makeToken() -> String { "a" }
        """
      Then neither discovery nor the macro can make Visit
      And the macro's warning about Visit says "property `token` is written without its type"
      And discovery's summary says:
        """
        types needing manual gen() (1):
          [1] property written without its type
            - Visit (write the type of `token`)
        """

  Rule: An `init` is not used if it can refuse its argument, ignores it, or is async

    Scenario Outline: The only `init` <what>
      Given the source file:
        """swift
        struct Pages: Equatable {
            let numbers: [Int]
            <init>
        }
        """
      Then neither discovery nor the macro can make Pages

      Examples:
        | what                    | init                                                                     |
        | can return nil          | init?(text: String) { return nil }                                       |
        | can throw               | init(text: String) throws { numbers = [] }                               |
        | is async                | init(count: Int) async { numbers = [] }                                  |
        | states what it needs    | init(count: Int) { precondition(count > 0); numbers = Array(1...count) } |
        | only reserves room      | init(minimumCapacity: Int) { numbers = [] }                              |
        | is for a string literal | init(stringLiteral value: String) { numbers = [] }                       |

    Scenario: An `init` that takes nothing always makes the same value
      Given the source file:
        """swift
        struct Flags: Equatable {
            var logs = false
            init() {}
        }
        """
      Then neither discovery nor the macro can make Flags
      And the macro's warning about Flags says "`init()`, and it gives `logs` the same value every time"

    # `logger` has a default, so `User(id:)` would do. Today `Logger` stops the generator.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/118
    @wip
    Scenario: An argument with a default can be left out
      Given the source file:
        """swift
        import os
        struct User: Equatable {
            let id: Int
            init(id: Int, logger: Logger = Logger()) { self.id = id }
        }
        """
      Then discovery and the macro both make User from:
        """
        Gen<Int>.int().map { User(id: $0) }
        """

  Rule: The test can't make what it can't reach

    Scenario Outline: <what> is private
      Given the source file:
        """swift
        struct Account: Equatable {
            <members>
        }
        """
      Then neither discovery nor the macro can make Account
      And the macro's warning about Account says "<reason>"

      Examples:
        | what          | members                                             | reason                                         |
        | A property    | let id: Int; private let pin: Int                   | stored property `pin` is declared `private`    |
        | A cache       | let id: Int; private var hits = 0                   | stored property `hits` is declared `private`   |
        | The only init | let id: Int; private init(id: Int) { self.id = id } | every initializer the type declares is private |

    Scenario: With a fileprivate property, only the macro can make the type
      The macro writes its test into the same file. Discovery writes another file.

      Given the source file:
        """swift
        struct Account: Equatable { let id: Int; fileprivate let pin: Int }
        """
      Then the macro makes Account from:
        """
        zip(Gen<Int>.int(), Gen<Int>.int()).map { Account(id: $0.0, pin: $0.1) }
        """
      And discovery can't make Account

  Rule: Classes, actors, empty enums and types declared elsewhere

    Scenario Outline: <what>
      Given the source file:
        """swift
        <declaration> {
            <contents>
            static func == (left: Session, right: Session) -> Bool { true }
        }
        """
      Then neither discovery nor the macro can make Session
      And the macro's warning about Session says "<reason>"

      Examples:
        | what                          | declaration                      | contents                    | reason                                                             |
        | An actor                      | actor Session: Equatable         | init(id: Int) {}            | memberwise derivation supports structs only                        |
        | An enum with no cases         | enum Session: Equatable          |                             | the enum declares no cases, so it has no values to generate        |
        | An enum made only of itself   | indirect enum Session: Equatable | case both(Session, Session) | case `both` has an associated value of type `Session`              |

    # Discovery skips it, and says why.
    Scenario: A class that isn't `Sendable`
      Given the source file:
        """swift
        final class Session: Equatable {
            init(id: Int) {}
            static func == (left: Session, right: Session) -> Bool { true }
        }
        """
      Then the macro can't make Session
      And the macro's warning about Session says "the class is not `Sendable`, and a property check's inputs must be"
      And discovery writes no check

    # Discovery reads the `init` of a struct only. Its summary says "class with no callable initializer", which is wrong.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/145
    @wip
    Scenario: A `Sendable` class is made through its `init`
      Given the source file:
        """swift
        final class User: Equatable, Sendable {
            let email: String
            init(email: String) { self.email = email }
            static func == (left: User, right: User) -> Bool { left.email == right.email }
        }
        """
      Then discovery and the macro both make User from:
        """
        Gen<Character>.letterOrNumber.string(of: 0...8).map { User(email: $0) }
        """

    Scenario: A type the target only extends
      Discovery was given no source for the library that declares it.

      Given the source file:
        """swift
        import Shop
        extension Price: Equatable {
            public static func == (left: Price, right: Price) -> Bool { left.cents == right.cents }
        }
        """
      Then discovery can't make Price
      And discovery's summary says:
        """
        types needing manual gen() (1):
          [1] declaration not in this target
            - Price
        """

    # The PRD says a type in a dictionary of itself is made, with the empty dictionary to end it. A list, a set and an
    # optional do count as an end.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/146
    @wip
    Scenario: A dictionary can end a type that contains itself
      Given the source file:
        """swift
        struct Folder: Equatable { let subfolders: [String: Folder] }
        """
      Then discovery makes Folder from:
        """
        zip(Gen<Character>.letterOrNumber.string(of: 0...8), __genFolder(4)).dictionary(ofAtMost: 0...8).map { Folder(subfolders: $0) }
        """
