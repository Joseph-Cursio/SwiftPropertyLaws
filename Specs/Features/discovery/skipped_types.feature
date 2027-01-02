Feature: Types that discovery finds but writes no suite for
  The generated file is a test file of its own, so it can check only types that it can name and that are Sendable. Some
  checks also need the type to be Equatable. One suite that doesn't compile would stop the whole test target. Discovery
  leaves such types out, and lists them with the reason in the generated file and in the summary it prints
  (docs/Protocols/SwiftPropertyLaws PRD.md, §5.3).

  Rule: The generated file must be able to name the type

    Scenario: Private and fileprivate types are skipped
      Given the source file:
        """swift
        struct Price: Equatable {
          let cents: Int
        }

        private struct Rebate: Equatable {
          let percent: Int
        }

        fileprivate struct Coupon: Equatable {
          let code: String
        }
        """
      Then discovery writes these checks:
        | type  | checks    |
        | Price | Equatable |
      And discovery skips these types:
        | type   | reason                                                  |
        | Coupon | declared `fileprivate` — not nameable from another file |
        | Rebate | declared `private` — not nameable from another file     |

    # Today `Order.Line` gets a suite, which can't name it.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/115
    @wip
    Scenario: A type inside a private type is skipped too
      Given the source file:
        """swift
        private struct Order {
          public struct Line: Equatable, Sendable {
            let quantity: Int
          }
        }
        """
      Then discovery writes no check
      And the generated file names only the types "Order, Order.Line"

    # `package` lets every module of the package use `Token`, the test target too. Today it is skipped: "declared in
    # `Core` and not `public`". The PRD (§5.3) says so as well, but this suite would compile.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/128
    @wip
    Scenario: A package type of another module gets its suite
      Given the target depends on the module Core, which has the source file:
        """swift
        package struct Token {
          package let id: Int
          package init(id: Int) { self.id = id }
        }
        """
      And the source file:
        """swift
        extension Token: Identifiable {}
        """
      Then discovery writes these checks:
        | type  | checks       |
        | Token | Identifiable |

  Rule: The type must be Sendable, because every law check asks for it

    Scenario: A public type that doesn't say it is Sendable is skipped
      Given the source file:
        """swift
        public struct Price: Equatable {
          public let cents: Int
        }
        """
      Then discovery writes no check
      And discovery skips these types:
        | type  | reason                                                                       |
        | Price | `public` without a `Sendable` conformance — the law entry points require one |

    # Swift works out by itself whether a struct or an enum that isn't public is Sendable.
    Scenario Outline: A type that is <access> need not say so
      Given the source file:
        """swift
        <access> struct Price: Equatable {
          let cents: Int
        }
        """
      Then discovery writes these checks:
        | type  | checks    |
        | Price | Equatable |
      And discovery skips no type

      Examples:
        | access   |
        | internal |
        | package  |

    # Every `Error` is Sendable, and every `LocalizedError` is an `Error`.
    Scenario Outline: A public type that declares `<declares>` is Sendable
      Given the source file:
        """swift
        public struct PaymentFailure: <declares>, Equatable {
          public let code: Int
        }
        """
      Then discovery writes these checks:
        | type           | checks    |
        | PaymentFailure | Equatable |
      And discovery skips no type

      Examples:
        | declares            |
        | Sendable            |
        | @unchecked Sendable |
        | Error               |
        | Swift.Error         |
        | LocalizedError      |

    Scenario: A public type can be Sendable through a protocol of the target's own
      Given the source file "Model.swift":
        """swift
        public protocol Model: Sendable {}
        """
      And the source file "Price.swift":
        """swift
        public struct Price: Model, Equatable {
          public let cents: Int
        }
        """
      Then discovery writes these checks:
        | type  | checks    |
        | Price | Equatable |
      And discovery skips no type

    # SwiftUI's `Shape` is Sendable, so this suite would compile. Discovery can't read a framework to find that out.
    # Should you be able to tell it, or should the reason name `Shape`?
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/115
    @undecided
    Scenario: A public type that is Sendable only through a framework's protocol is skipped
      Given the source file:
        """swift
        import SwiftUI

        public struct Ticket: Shape, Equatable {
          public let width: Double
          public nonisolated func path(in rect: CGRect) -> Path { Path() }
        }
        """
      Then discovery writes no check
      And discovery skips these types:
        | type   | reason                                                                       |
        | Ticket | `public` without a `Sendable` conformance — the law entry points require one |

    # Swift works it out for a public type too if it is `@frozen` (SE-0302), so this suite would compile. Today `Pixel`
    # is skipped as not Sendable.
    # https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/127
    @wip
    Scenario: A frozen public type need not say so
      Given the source file:
        """swift
        @frozen public struct Pixel: Hashable {
          public var value: UInt32
        }
        """
      Then discovery writes these checks:
        | type  | checks   |
        | Pixel | Hashable |

    # Swift doesn't work it out for a class like this one.
    Scenario: A class that doesn't say it is Sendable is skipped, even if it isn't public
      Given the source file:
        """swift
        final class Counter: Equatable {
          var count = 0

          static func == (left: Counter, right: Counter) -> Bool {
            left.count == right.count
          }
        }
        """
      Then discovery writes no check
      And discovery skips these types:
        | type    | reason                                                                      |
        | Counter | a class without a `Sendable` conformance — the law entry points require one |

    Scenario: A class on the main actor need not say so
      Given the source file:
        """swift
        @MainActor
        final class Session: Equatable {
          let id: Int
          var isOpen = false

          nonisolated init(id: Int) { self.id = id }

          nonisolated static func == (left: Session, right: Session) -> Bool {
            left.id == right.id
          }
        }
        """
      Then discovery writes these checks:
        | type    | checks    |
        | Session | Equatable |
      And discovery skips no type

    # In Swift 5 mode this compiles, with a warning.
    Scenario: A class with a `gen()` of its own keeps its suite
      Given the source file:
        """swift
        final class Counter: Equatable {
          var count = 0

          static func == (left: Counter, right: Counter) -> Bool { left.count == right.count }
          static func gen() -> Generator<Counter, some SendableSequenceType> { Gen.always(Counter()) }
        }
        """
      Then discovery writes these checks:
        | type    | checks    |
        | Counter | Equatable |
      And discovery skips no type

  Rule: A check must name a concrete type

    Scenario: A generic type is skipped, and so is a type inside it
      Given the source file:
        """swift
        struct Basket<Item>: Equatable {
          let size: Int

          enum Label: Equatable {
            case gift, sale
          }
        }
        """
      Then discovery writes no check
      And discovery skips these types:
        | type         | reason                                                                                                                  |
        | Basket       | generic — a check has to name a concrete type, so write it by hand, with `Basket<…>` filled in                          |
        | Basket.Label | inside the generic type `Basket` — a check has to name a concrete type, so write it by hand, with `Basket<…>` filled in |

    Scenario: A generic type keeps its suite if its `gen()` says what the parameter is
      Given the source file:
        """swift
        struct Basket<Item>: Equatable, Sendable {
          let size: Int
        }

        extension Basket where Item == Int {
          static func gen() -> Generator<Basket, some SendableSequenceType> {
            Gen<Int>.int().map { Basket(size: $0) }
          }

          struct Label: Equatable {
            let text: String
          }
        }
        """
      Then discovery writes these checks:
        | type         | checks    |
        | Basket       | Equatable |
        | Basket.Label | Equatable |

  Rule: A check that compares values needs the type to be Equatable

    Scenario: A type is skipped when all its checks compare values and it isn't Equatable
      Given the source file:
        """swift
        struct Settings: Codable {
          let volume: Int
        }

        struct Total: Codable, Monoid {
          let sum: Int
        }
        """
      Then discovery skips these types:
        | type     | reason                                                                              |
        | Settings | no `Equatable` conformance found — the check for Codable compares values            |
        | Total    | no `Equatable` conformance found — the checks for Codable, Monoid compare values    |

  Rule: A type with nothing to check isn't skipped, but it gets no suite either

    Scenario: A type that declares none of the protocols the kit checks is only a comment in the file
      Given the source file:
        """swift
        struct Formatter {
          let digits: Int
        }
        """
      Then the generated file has these lines together:
        """
        // Formatter — Sources/Demo/Demo.swift:1 (primary)
        // No emit-able stdlib conformance recognized.
        """
      And discovery writes no check
      And discovery skips no type
