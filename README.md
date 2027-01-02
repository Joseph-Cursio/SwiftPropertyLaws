# SwiftPropertyLaws

Property-based checks that a Swift type keeps the promises of the protocols it conforms to. They catch mistakes the compiler can't, in conformances to the standard library's protocols and to a few of the kit's own.

> This is an experiment in property-based testing. I selected Swift's protocols to start because many have clearly identifiable properties. 

> **Status:** released. The [releases page](https://github.com/Joseph-Cursio/SwiftPropertyLaws/releases) says what changed in the newest versions, and [Status](#status) below says what the package doesn't do.

## The problem

Swift's compiler enforces the *structural* contract of a protocol — methods exist with correct signatures. It does not and cannot enforce the *behavioral* contract. All three of these compile cleanly:

```swift
// Violates Equatable.symmetry: x == y differs from y == x
extension MyType: Equatable {
    static func == (lhs: MyType, rhs: MyType) -> Bool {
        return lhs.priority > rhs.priority
    }
}

// Violates Hashable: equal values produce different hashes
extension MyType: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(UUID())  // breaks Dictionary, Set
    }
}

// Violates Codable round-trip fidelity
extension MyType: Codable {
    // encode omits a field; decode provides a default
    // decode(encode(x)) ≠ x for non-default values
}
```

Each is a real production bug class. None is caught by `swift build`.

## What it covers

**The standard library's protocols.** [PRD §4.3](docs/Protocols/SwiftPropertyLaws%20PRD.md#43-supported-protocol-laws) lists every law.

| Protocols | What the laws check |
|---|---|
| `Equatable`, `Hashable` | `==` is reflexive, symmetric and transitive. Equal values have equal hashes, a hash stays the same while the program runs, and hashes are spread out. |
| `Comparable`, `Strideable` | `<` never holds between a value and itself, the order is transitive and total, and the other operators agree with it. `advanced(by:)` and `distance(to:)` undo each other. |
| `Codable`, `RawRepresentable`, `LosslessStringConvertible` | A value comes back the same from its encoded form, its raw value or its text. `Codable` can also compare only the fields you list, or use an equality of yours. |
| `Identifiable`, `CaseIterable` | `id` is the same each time it is read. `allCases` has no case twice, and leaves out none that the generator gives. |
| `IteratorProtocol`, `Sequence`, `Collection`, `BidirectionalCollection`, `RandomAccessCollection`, `MutableCollection`, `RangeReplaceableCollection` | An iterator that has ended stays ended. The count, the indices and the iterator agree, in both directions. Swaps, insertions and removals do what they say. |
| `SetAlgebra` | Union, intersection, subtraction and symmetric difference follow the laws of sets, and each mutating form gives the same result as its non-mutating one. |
| `AdditiveArithmetic`, `Numeric`, `SignedNumeric`, `BinaryInteger`, `SignedInteger`, `UnsignedInteger`, `FixedWidthInteger` | The laws of arithmetic, division with remainder, bitwise operations, and what is reported on overflow. |
| `FloatingPoint`, `BinaryFloatingPoint` | Infinity, zero, signs, neighbouring values, and the parts a number is made of. The NaN laws run only with `LawCheckOptions.allowNaN`. |
| `StringProtocol` | Converting to `String` keeps the content, and changing case twice is the same as once. |

**The kit's own protocols**, for promises the standard library has no protocol for ([PRD §4.9](docs/Protocols/SwiftPropertyLaws%20PRD.md#49-kit-defined-protocols)):

| Protocols | What the laws check | Macro |
|---|---|---|
| `Semigroup`, `Monoid`, `CommutativeMonoid`, `Group`, `Semilattice` | `combine(_:_:)` is associative and, depending on the protocol, has an identity, has inverses, is commutative or is idempotent. For types with a `merge` or `union` that isn't `+`. | `@PropertyLawSuite` |
| `Ring` | An addition and a multiplication that work together. | `@PropertyLawSuite` |
| `InteractionInvariant`, and five protocols that refine it | A rule about an app's state holds after every action sent to its reducer. | `@InteractionInvariantTests` |
| `ValueSemantic` | Changing a copy leaves the original alone. | `@ValueSemanticTests` |
| `StableIdentity` | Changing an object doesn't change its hash or what it equals, so it is safe in a `Set`. | `@StableIdentityTests` |
| `DefensiveCopy` | A class's `copy()` gives a new, equal and independent object. | `@DefensiveCopyTests` |

**Opt-in products**, kept apart so that your build only includes their dependency if you use them ([PRD §4.10](docs/Protocols/SwiftPropertyLaws%20PRD.md#410-opt-in-products)):

| Product | What it adds | Built on |
|---|---|---|
| `PropertyLawAsync` | A check of your own `AsyncSequence` operator on a simulated clock: what it does on cancellation, on failure and when the consumer leaves. Also laws for some of swift-async-algorithms' operators, and `withJobOrders`, which runs [your own async tests in many orders](#your-own-async-tests-in-many-orders). | swift-async-algorithms |
| `PropertyLawCollections` | Generators and laws for `Deque`, `OrderedSet`, `Heap` and the other swift-collections types. | swift-collections |
| `PropertyLawComplex` | A generator for `Complex<Double>` that includes the edge cases. | swift-numerics |
| `PropertyLawSyntax` | Generators for swift-syntax nodes. | swift-syntax |
| `PropertyLawMinimalTypes` | Collections that do no more than their protocol asks, for testing generic code, and a `Codable` codec that shows what JSON hides. | nothing more |

`PropertyLawCore` and `PropertyLawSyntaxSupport` are for tools that generate checks.

There are also checks for a comparator that you pass to `sorted(by:)` (`checkStrictWeakOrderingLaws`), and for a law of your own over every case of a small set (`checkEveryCase`).

**Inherited laws run too.** `checkComparable…` also runs Equatable's laws, and `checkRandomAccessCollection…` runs those of the whole chain down to `IteratorProtocol`. Pass `laws: .ownOnly` to leave them out. Two groups run fewer than you might expect:
- The numeric, `SetAlgebra` and `StringProtocol` checks don't run the laws of `Equatable`, `Hashable` or `Comparable`. Check those separately.
- The `FloatingPoint` check runs only two of the arithmetic laws, that `+` and `*` give the same result in either order. Rounding breaks most of the others.

## Installation

Add the package to `dependencies` in `Package.swift`:

```swift
.package(url: "https://github.com/Joseph-Cursio/SwiftPropertyLaws.git", from: "4.16.0")
```

Then add the products to a **test target**:

```swift
.testTarget(
    name: "MyAppTests",
    dependencies: [
        "MyApp",
        .product(name: "PropertyLawKit", package: "SwiftPropertyLaws"),
        // Only for `@PropertyLawSuite` and the kit's other macros:
        .product(name: "PropertyLawMacro", package: "SwiftPropertyLaws")
    ]
)
```

**Don't add them to your app's target, or to a library that the app links.** Both products use Swift Testing, which is only there while tests run. On macOS such an app builds, then stops at launch with `Library not loaded: @rpath/Testing.framework`.

| Way to use it | What it needs |
|---|---|
| [Manual call](#1-manual-call) | `PropertyLawKit` in the test target. |
| [`@PropertyLawSuite`](#2-propertylawsuite-peer-macro) | `PropertyLawMacro` in the target that declares the type, because the macro writes the tests beside the type. So use it for types declared in a test target. |
| [Whole-module discovery](#3-whole-module-discovery-swift-package-plugin) | `PropertyLawKit` in the test target. The target that is scanned needs nothing. |

Needs Swift 6.1 or later, and macOS 14, iOS 17, tvOS 17, watchOS 10 or visionOS 1 or later. The [release notes](docs/releases) say which systems and Swift versions a release was tested on, Linux included.

## Three ways to use it

### 1. Manual call

Say how to make values of your type, and get back one `CheckResult` for each law:

```swift
import MyApp
import PropertyLawKit
import Testing

@Test func versionLaws() async throws {
    try await checkComparablePropertyLaws(
        for: Version.self,
        using: zip(Gen<Int>.int(in: 0 ... 9), Gen<Int>.int(in: 0 ... 9))
            .map { Version(major: $0, minor: $1) }
    )
}
```

`Gen` and `zip` come from [swift-property-based](https://github.com/x-sheep/swift-property-based), which `PropertyLawKit` re-exports. The type has to be `Sendable`. A `public` type has to say so itself, and so does a class: Swift doesn't work it out for those.

A broken Strict law throws `PropertyLawViolation`, which gives the values that broke it and a seed to run the same check again.

### 2. `@PropertyLawSuite` peer macro

Attach it to a type. The macro reads the protocols listed in the type's declaration and writes a test struct beside it, with one test for each protocol it knows:

```swift
import PropertyLawMacro
import Testing

@PropertyLawSuite
struct Bookmark: Hashable, Codable {
    let page: Int
    let label: String
}
```

becomes:

```swift
struct BookmarkPropertyLawTests {
    @Test func hashable_Bookmark() async throws { /* ... */ }
    @Test func codable_Bookmark() async throws { /* ... */ }
}
```

A protocol whose laws another check already runs gets no test of its own: with `Equatable, Hashable`, only the Hashable test is written. The macro warns about a type that is `Codable`, or anything else whose check compares values, when nothing in its declaration can make it `Equatable`: the test then compiles only if an extension, or a protocol of your own, adds it. To silence the warning, declare `Equatable` on the type itself, and not in an extension too.

All the macros that write a test also warn about a class that doesn't say it is `Sendable`, in a target in Swift 6 mode, where its test doesn't compile. Declare `Sendable` on the class itself. Swift accepts that for a `final` class with only `let`s of `Sendable` types. Any other needs `@unchecked Sendable`, and the compiler then no longer looks for data races on it, so that is up to you. The macro stays silent if it can't be sure, and so does any compiler before Swift 6.3.

Because the tests are written beside the type, the type's target links Swift Testing ([Installation](#installation)). For the types of an app, use one of the other two ways.

The macro sees only the declaration it is attached to. It writes no test for a conformance in an extension. It writes none for a generic type either, and warns, unless the type's `gen()` says what the parameters are. [Generators](#generators) says how it makes values.

### 3. Whole-module discovery (Swift Package Plugin)

For the types your app already has. The command reads a whole target and writes a test file, which you commit:

```bash
swift package --allow-writing-to-package-directory propertylawcheck discover --target MyApp
```

It writes `Tests/MyAppTests/PropertyLawTests.generated.swift`, with one suite for each type that conforms to a protocol the kit knows, wherever in the target the conformance is. The file imports `MyApp` with `@testable`, so internal types are checked too.

Some types get no suite, and the file's header lists them with the reason: those that are `private` or `fileprivate`, `public` ones that don't say they are `Sendable`, classes that aren't `Sendable`, generic types and the types inside them, and those that are `Codable`, or anything else whose check compares values, but not `Equatable`. Check a generic type by hand, with a concrete type such as `Box<Int>`. A type that has other checks too keeps those, and a comment names the one left out. `Equatable` can also come from an extension, a protocol of your own or a superclass. An extension in your test target isn't seen, so put it in the target itself. A conditional conformance gets no check either.

Some types can still get a test that doesn't compile. One that isn't `Equatable` does if it has a superclass, protocol or attribute that discovery doesn't know, because then it can't be sure. So does a `Sequence` whose elements aren't `Equatable`. Leave the test out, as described below.

Options:

| Flag | Effect |
|---|---|
| `--output <path>` | Write the generated file somewhere other than the default. |
| `--extra-import <Module>` | Add `import <Module>` to the generated file. Repeatable. Use it for a package that supplies generators the emitted code calls, e.g. `--extra-import PropertyLawSyntax` so an emitted `Syntax.gen()` resolves. Never inferred, and the target's own module is ignored. |
| `--scaffold-out <path>` | Also write best-effort `gen()` stubs for types that derive only partly, with `<#…#>` placeholders, to a separate file for review. |
| `--advisory` | Print missing-conformance and round-trip suggestions to stderr. The generated file is unchanged. |
| `--advisory-min <low\|medium\|high>` | Confidence floor for `--advisory`. Defaults to `high`, and does nothing without `--advisory`. |

Running it again overwrites the file. With no source changes the result is the same, except that the comments hold absolute paths, so another checkout gives a different file ([issue 135](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/135)).

To leave out one test, add the line `// property-law-suppress: <protocol>_<TypeName>`, such as `hashable_Bookmark`, with nothing after the name. The next run keeps the line and leaves the test out.

### Generators

The macro and the discovery command work out how to make values of a type:

| Type | Values |
|---|---|
| A `CaseIterable` enum | `Gen<Status?>.element(of: Status.allCases).compactMap { $0 }` |
| Any other enum | One of its cases, with values for what the case carries. |
| A struct with no `init` of its own | A value for each stored property: `zip(Gen<Int>.int(), Gen<Character>.letterOrNumber.string(of: 0...8)).map { Bookmark(page: $0.0, label: $0.1) }` |
| A struct with its own `init` | A value for each parameter of the first `init` that can be used. |

A property or parameter can be one of the standard library's basic types, one of a few from Foundation such as `Date` and `UUID`, or an optional, array, set or dictionary of those. The discovery command also handles other types in your target, and types of the modules it depends on, if a test can make them: a struct there needs a public `init`. The macro can't, because it doesn't see them. The macro does handle a class that is declared `Sendable`, through its `init`, which the command can't do yet ([issue 145](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/145)).

A property written without its type, such as `var retries = 3`, gets a value too, if the initial value shows the type. Otherwise write the type. The macro also needs it for a number with a property wrapper, as in `@Money var price = 9.99`, because it can't see what `Money` holds.

**When nothing fits, the test doesn't compile** until you write a `static func gen()`, which is what it calls. A weak generator would have given you a test that passes without checking much. The macro also gives a warning with the reason, and `--scaffold-out` writes a first draft.

**Your own `gen()` wins,** with one catch: the macro only sees it inside the type's own braces. In an extension it is used only when the macro can't make a generator itself, and otherwise ignored without a word. The discovery command finds it anywhere in the target.

```swift
@PropertyLawSuite
struct Bookmark: Hashable, Codable {
    let page: Int
    let label: String

    static func gen() -> Generator<Bookmark, some SendableSequenceType> {
        zip(Gen<Int>.int(in: 1 ... 900), Gen<Character>.letterOrNumber.string(of: 1 ... 20))
            .map { Bookmark(page: $0, label: $1) }
    }
}
```

Write one when the derived values don't suit the type:
- **Its laws add or multiply integers,** as a `Monoid`'s or a `Numeric` type's may. In 4.15.0 and earlier, derived integers come from the whole range, so `+` overflows and ends the test run. Draw them from `Gen<Int>.boundedForArithmetic()` instead. From 4.16.0 on, derived integers are already that small for most such types.
- **Its values follow a rule** that its `init` doesn't state, such as a percentage from 0 to 100.
- **It cares about text.** Derived strings are up to 8 letters and digits.
- **Its integers are rarely equal.** See [Laws that need equal values](#laws-that-need-equal-values).

[PRD §5.7](docs/Protocols/SwiftPropertyLaws%20PRD.md#57-generator-derivation) has the full rules.

## Your own async tests, in many orders

*On `main` only: this isn't in 4.16.0.*

An async test mostly runs its tasks in the same order, so it can pass a thousand times with a race in the code. `withJobOrders` runs the body of a test in the default order and then in 200 others, and fails on the first that breaks it. It needs no generator and no law, only the product `PropertyLawAsync` in your test target.

```swift
import PropertyLawAsync
import Testing

actor Session {
    private(set) var name: String?
    private var isSignedIn = true

    func refresh(_ loadName: @Sendable () async -> String) async {
        guard isSignedIn else { return }
        name = await loadName()
    }

    func signOut() {
        isSignedIn = false
        name = nil
    }
}

@Test func signingOutClearsTheName() async throws {
    try await withJobOrders { clock in
        let session = Session()
        async let signOut: Void = session.signOut()
        async let refresh: Void = session.refresh {
            try? await clock.sleep(for: .seconds(1))
            return "Ada"
        }
        _ = await (signOut, refresh)
        #expect(await session.name == nil)
    }
}
```

If the user signs out while the name is loading, the name comes back. The default order signs out first and passes, and a plain test rarely fails: in 1 to 4 of 100 runs when we tried it. The seeds find it every time:

```
Expectation failed: await session.name == nil
Caught error: This test fails when its tasks run in the order of seed 1. It passed in the default order.
  Expectation failed: await session.name == nil at SessionTests.swift:28:9
  Replay with seed: 1 (scheduling: seeded/1; threading: split-at-hops; …)
  To run only this order: withJobOrders(replaying: 1) { ... }
  (A lead, not a proof: some simulated orders need two threads at once, and a few may be impossible in your app.)
```

With `withJobOrders(replaying: 1)` in place of `withJobOrders`, the test runs in that order only, so you can use a debugger or `print`. Here the mistake is that `refresh` doesn't look at `isSignedIn` again after it has waited:

```swift
func refresh(_ loadName: @Sendable () async -> String) async {
    guard isSignedIn else { return }
    let loaded = await loadName()
    guard isSignedIn else { return }
    name = loaded
}
```

Now all the orders pass. Take the seed out again: it stands for that order only with the same code, compiler and build configuration.

**How to write one:**
- **Start both sides of a race as tasks,** as the two `async let` above do. A call that the body makes itself, right after it has started a task, gets to its actor before that task in every order. So this passes with the mistake in it:

  ```swift
  let refresh = Task { await session.refresh { … } }
  await session.signOut() // always first
  await refresh.value
  ```
- **Make everything inside the body.** It runs once for each order, and an object made outside keeps its state from one to the next.
- **Pause on the `clock` that you are given.** An hour on it takes no real time, because it moves on as soon as every task is waiting. Code that sleeps needs a clock passed in, as `any Clock<Duration>`.
- **Choose the lengths of the pauses yourself.** Seeds change which of the tasks that are ready goes first, and never which pause ends first. To see an old answer arrive after a newer one, give the old one the longer pause.
- **Use `#expect`, `#require` and `withKnownIssue` as usual,** but not in a `Task.detached`, where a failure leads to no seed.
- **Wait for the tasks you start, or cancel them.** One that is still waiting when the body returns fails the test, because a wake-up that never comes would otherwise go unnoticed. Pass `allowsUnfinishedTasks: true` if it is meant to stay. One that is asleep on the clock is cancelled. A failure that it records after that is only a known issue, which a passing test may then show once for each order.

**In XCTest:**
- Let the body throw, or use `XCTUnwrap`. A failing `XCTAssert` leads to the seed only with Swift 6.4 or later on Apple's platforms. Elsewhere it still fails the test, without a seed, even in a task that was asleep and is cancelled at the end.
- The body can't use `self`. Call static functions, and make what the test needs in the body.
- `XCTExpectFailure` covers an assertion in the body only if it is in the body too, as `XCTExpectFailure("…") { XCTAssert… }`.

**What a failure means.** The simulation takes turns on one thread. To stand in for a second thread, it also lets another task run in some places where your app has one thread carry straight on, and nobody has shown that every such order can happen in an app. So look at the order before you believe it. With `threading: .singleThreaded` (and `import PropertyLawKit`) those places are left out, and a failure that remains needs only one thread. That also leaves out real races between two threads. A pass is evidence, not a proof, as 200 orders can be a small part of all there are.

**What it can't judge.** The test fails, which is no verdict on your code, when the code under test uses one of the things below. It says that work left the simulation. If the test waits for that work for more than 100 ms, it says instead that it got stuck, and that real work may be why.
- `Task.sleep`, or another real clock;
- `MainActor`. That rules out most view models, and every type without an isolation of its own in a target that is isolated to `MainActor` by default, as new app projects in Xcode are;
- an actor with an executor of its own;
- the network, files, and callbacks from other threads;
- `Task.yield()` once the task has called an actor;
- an actor shared with a test that runs at the same time, such as a singleton or a global actor. Put those tests in one suite with `.serialized`.

**What it can't see or stop:**
- a race between two threads with no `await` in between, such as a value that is read under a lock and written back under the lock taken again. What stands between two `await`s is never interrupted;
- a loop that never suspends. It hangs the test;
- a `Task.detached` that is still running when the body returns;
- real work that is left behind for more than 100 ms. It is reported as a task left waiting. With `allowsUnfinishedTasks: true` it passes, and so does shorter work once the orders have waited about a second in all for such tasks.

The checks of your own `AsyncSequence` operators can try random orders too: pass `options: LawCheckOptions(scheduling: .seeded)`. Each trial then runs in an order of its own.

## Strictness tiers

Not every law is universally true in idiomatic Swift. `Hashable` allows hash collisions; `Comparable` on `Float`/`Double` fails for `NaN`; `Codable` round-trips are intentionally lossy in many real schemas. The kit classifies every law:

| Tier | Behavior on violation under `EnforcementMode.default` |
|---|---|
| **Strict** | Throws, so the test fails. Reflexivity, symmetry, transitivity, count consistency, etc. |
| **Conventional** | Doesn't throw. Returned as a `.failed` result and recorded as a Swift Testing **warning**: the run prints it, the test passes. |
| **Heuristic** | Same as Conventional. Distribution sanity, etc. |

Pass `enforcement: .strict` and every tier throws. Warning severity needs Swift 6.3 or later; on an older toolchain Swift Testing records the violation as an error, which marks the test failed even though nothing throws.

[PRD §4.3](docs/Protocols/SwiftPropertyLaws%20PRD.md#43-supported-protocol-laws) gives the tier of every law.

## Laws that need equal values

Three laws only test anything when the values a trial draws are equal:

| Law | Tests something only when |
|---|---|
| `Hashable.equalityConsistency` | `x == y` |
| `Equatable.transitivity` | `x == y` and `y == z` |
| `Comparable.antisymmetry` | `x <= y` and `y <= x` |

On every other trial they pass without checking anything. A trial draws its values independently, so the wider the generator, the rarer equal values get. Take a type whose `==` compares whole dollars while the synthesized `hash(into:)` uses every cent:

```swift
struct Money: Hashable {
    let cents: Int
    static func == (lhs: Money, rhs: Money) -> Bool {
        lhs.cents / 100 == rhs.cents / 100
    }
}
```

`Money(cents: 250) == Money(cents: 299)`, but the two hash differently, so a `Set<Money>` can hold both. An ordering by `abs(cents)` has the same problem with antisymmetry: `5` and `-5` are each `<=` the other but aren't equal. How often the default 1 000 trials catch each bug, measured over 100 seeds:

| `Gen<Int>.int(in: …).map(Money.init(cents:))` | dollar `==` caught | `abs` ordering caught |
|---|---|---|
| `-1_000_000 ... 1_000_000` | 7% | 0% |
| `-10_000 ... 10_000` | 100% | 6% |
| `-150 ... 150` | 100% | 95% |
| `0 ... 299` | 100% | 0% |

What to do:

- **Narrow the generator** until equal values turn up often, and keep the values that break the law within range. `0 ... 299` catches the dollar bug, usually on the first trial, but can never catch the `abs` bug, because it has no negative values. Keep the wide generator too: it's what reaches the rest of the domain.
- **Or walk a small set of values.** `checkEquatablePropertyLaws(overEvery:)`, `checkHashablePropertyLaws(overEvery:)` and `checkComparablePropertyLaws(overEvery:)` test every pair and triple of an explicit list, so the equal values are there by construction:

  ```swift
  try await checkHashablePropertyLaws(
      overEvery: Every.elements("money", in: (-3 ... 3).map(Money.init(cents:)))
  )
  ```

- **Or compare every pair of the draws.** By default each trial draws its own values. With `equalValuePairing: .everyPairOfDraws`, these three laws compare every value the budget drew with every other one, so they find the equal values that were drawn but never landed in the same trial:

  ```swift
  try await checkHashablePropertyLaws(
      using: Gen<Int>.int(in: -1_000_000 ... 1_000_000).map(Money.init(cents:)),
      options: LawCheckOptions(equalValuePairing: .everyPairOfDraws)
  )
  ```

  It finds both bugs without your knowing where the equal values are. Measured at `.standard` over 200 seeds:

  | Bug, range | default | `.everyPairOfDraws` | `.recentDraws(window: 32)` |
  |---|---|---|---|
  | dollar `==`, `-1_000_000 ... 1_000_000` | 5% | 100% | 74% |
  | `abs` ordering, `-10_000 ... 10_000` | 8% | 100% | 84% |
  | `abs` ordering, `-1_000_000 ... 1_000_000` | 0% | 20% | 2% |
  | non-transitive `==`, `-10_000 ... 10_000` | 0% | 86% | 2% |

  The cost grows with the square of the budget: 1 000 draws make 499 500 comparisons, and 10 000 draws make 50 million. It's cheap when `==` is cheap or when generating values is the expensive part. It's expensive when `==` does real work. For a type whose `==` sorts 100 elements, the Hashable suite at `.standard` takes 218 s of CPU instead of 3 s. Use it at `.sanity` or `.standard`. Where that's too slow, use `.recentDraws(window: 32)`, which compares each draw with the 32 before it at linear cost. It keeps most of the gain for `equalityConsistency` and `antisymmetry`, but little for `transitivity`, which needs two equal pairs that share a value.

  When pooled, a result's `trials` counts draws, `pairedDraws` reports how many pairs were compared, and `applications` counts among those pairs. The seed replays the same pool.

- **Check `applications`.** Each of these laws reports on its `CheckResult` how many trials its condition held in. `0` means it passed without testing anything.

The kit can't build the equal pairs itself. Without knowing the type, the only value it can make that equals `x` is `x` itself, or a copy of it, and an identical pair can't break any of these laws. The one law that pairing `x` with itself does test is `Comparable.irreflexivity` (`!(x < x)`), which the kit checks directly, so a `<` written as `<=` is caught at any range.

## Suppressions

When a law-check legitimately doesn't apply (`NaN` reflexivity on a `Float`-bearing type, intentional Codable lossiness, etc.) suppress at the call site:

```swift
try await checkEquatablePropertyLaws(
    for: MyType.self,
    using: Gen.myType(),
    options: LawCheckOptions(
        suppressions: [
            .skip(.equatable(.reflexivity), reason: "NaN by design")
        ]
    )
)
```

Two kinds:

- `.skip` — don't run the check; record `.suppressed(reason:)` in the result with `trials: 0`.
- `.intentionalViolation` — run the check; if it would fail, record `.expectedViolation(reason:counterexample:)` instead of `.failed`.

Neither kind throws or warns, whatever the `EnforcementMode`. The exception is a budget of no trials: a check that draws its values then fails a law marked `.intentionalViolation` too, because the law never ran.

Nothing prints them. They are only in the results that the check returns, so read those if you want to know what is suppressed.

## Confidence reporting

Each `CheckResult` says what the check did, not only whether it passed: the tier, the number of trials, the seed, the environment (Swift version and backend), and where they apply the near-misses and how often a law's condition held. [PRD §4.6](docs/Protocols/SwiftPropertyLaws%20PRD.md#46-confidence-reporting) lists them all. When a check throws, `PropertyLawViolation.allResults` has the laws that didn't fail as well.

A pass is evidence, not a proof. The exception is a check over every case of a small set (`overEvery:`), whose result says how many of the cases it covered.

To run a failure again, pass its seed in `LawCheckOptions`. If you store a seed, store the environment too and pass it as `expectedReplayEnvironment`: the check then refuses to run under another backend or another Swift version, except that it takes 6.3 and anything newer for the same version. It can't tell that your generator or the kit has changed since, and then the same seed may test other values ([issue 168](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/168)).

## Status

Everything above is released, except where it says otherwise. What the package doesn't do:

- **Discovery and the macro leave out three protocols.** `Strideable`, `IteratorProtocol` and `CaseIterable` need a call by hand. A `Strideable` type does get the Comparable check.
- **`--advisory` only suggests.** It prints likely missing conformances (`Equatable`, `Hashable`, `Comparable` and `Codable`), and pairs of functions such as `encode` and `decode` that should undo each other. `@Discoverable(group:)` marks two functions as such a pair. It never writes a test for them.
- **There is one random engine,** swift-property-based. You can plug in another through `PropertyBackend`, although some checks don't use it yet ([PRD §4.5](docs/Protocols/SwiftPropertyLaws%20PRD.md#45-backend-abstraction)).
- **Known gaps are written down.** Where the package falls short of its documentation, a scenario tagged `@wip` in [`Specs/Features`](Specs/Features) says what should happen and links to the issue.

The package has also been tried on other people's code: discovery on four open-source packages, checks on types from other packages and from Foundation, and a search of package histories for bugs it could have caught, which found none that a public API reaches. [`Validation/FINDINGS.md`](Validation/FINDINGS.md) has the results.

## Documentation

- **[`Specs/Features`](Specs/Features)** — what the package does, as Gherkin scenarios that run as tests: which checks discovery writes, what each group of laws catches, and how a failure reads. [`Specs/README.md`](Specs/README.md) says how to run and read them, and [`Specs/STEPS.md`](Specs/STEPS.md) lists the steps they may use.
- **[`docs/Protocols/SwiftPropertyLaws PRD.md`](docs/Protocols/SwiftPropertyLaws%20PRD.md)** — design specification, the load-bearing reference for what the kit does and why.
- **[`docs/Protocols/Swift Standard Library Protocols.md`](docs/Protocols/Swift%20Standard%20Library%20Protocols.md)** — structural inventory of all ~78 stdlib protocols (Inherits / Requirements / one-liner). Laws and coverage live in PRD §4.3 and §4.3 Coverage Scope.
- **[`docs/SwiftInferProperties PRD.md`](docs/SwiftInferProperties%20PRD.md)** — design for the downstream SwiftInferProperties package (signature-pattern matcher + test lifter).
- **[`CLAUDE.md`](CLAUDE.md)** — repository state, design decisions baked into the current PRD, build instructions.

## Build & test

```bash
swift package clean && swift test
swiftlint lint

# Everything to pass before a merge: SwiftLint, build, unit tests, specs, unused imports,
# SwiftLint's other analyzer rules, which take most of the time, and the other platforms' builds
Scripts/check.sh
```

A passing run reports many known issues. They are deliberate: the `@wip` scenarios, and tests of the kit's own warnings. `swiftlint lint` takes its rules from [SwiftLintConfig](https://github.com/Joseph-Cursio/SwiftLintConfig), cloned beside this repository; it reports only the public-API items deferred to the next major version.

## License

MIT — see [LICENSE](LICENSE).
