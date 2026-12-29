# Desired outcomes

What people should be able to do with SwiftPropertyLaws, the features that serve each outcome, and what is missing. **Seven of the eight outcomes have features, and one has none:** adding the package and keeping it up to date. The second outcome, getting checks written for you, has the most known bugs. Nearly all the [unfinished scenarios](README.md#reading-a-feature) are there, and some generated tests don't compile. To choose what to do, start with [What to work on next](#what-to-work-on-next).

SwiftPropertyLaws is for Swift developers who want their tests to show that their own types and operators behave as they promise. Two of its products, `PropertyLawCore` and `PropertyLawSyntaxSupport`, are for people who build tools on it, and this page leaves them out.

A **law** is one promise, such as "equal values have equal hashes". A **check** tries a protocol's laws on many values, by default in 1,000 **trials**. The values come from a **generator**, which you can write yourself as a `gen()` function, and a **seed** makes the same values come up again. You call a check yourself, or have the tests written by the `@PropertyLawSuite` **macro** or by **discovery**, a command that reads a whole target. The README shows [all three ways](../README.md#three-ways-to-use-it).

A *feature* here is a file of *scenarios*, examples that [run as tests](README.md#reading-a-feature). Each is listed once, under the outcome it mainly serves, though several serve more than one. Passing scenarios show that the package does what its specs say, not that an outcome is met. So each outcome ends with a *met when*: how you could tell, and the evidence so far. Before that comes what falls short:

- A **gap** is something the docs promise that no scenario shows. It may work, and may have unit tests.
- A **mismatch** is something the docs promise that the package doesn't do.
- **Not met** is where the package does what its docs say, and that isn't enough.
- An **open question** is one that nobody has decided yet.

**The README is ahead of the release.** It says that everything it describes is released, [except where it says otherwise](../README.md#status). But some of it came after 4.16.0, the version it tells you to install, and [isn't marked](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/244). This page is about `main`.

**How far to trust this page.** The measurements are the maintainer's own, many of them on made-up types. The gaps were found by reading the docs, the features, the code and the open issues on 29 December 2026, not by using the package. Where an entry says *tried*, it was run that day too, on made-up types, with Swift 6.4.4 and, unless it says otherwise, `main`. Only the gaps that matter most to a user are here. For the rest, see the [open issues](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues) and [what has no scenario yet](README.md#what-has-no-scenario-yet). The docs have errors of their own, listed in [#119](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/119), [#209](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/209) and [#210](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/210).

## What to work on next

The most serious first, as judged from this page on 29 December 2026. The order is a suggestion. The first two let a mistake through without a word. The other three stop people, and those people notice. Rarer silent problems, such as a type inside `#if` that gets no test, are left out and stay under their outcomes.

1. **A generated test can pass after trying only one value.** A property written without its type, as in `var retries = 3`, stays at 3 in every trial, and nothing says so. Someone whose `==` is wrong can get a green test. *Fix, small: one function, which the macro and discovery share, skips these properties.* [Issue 138](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/138), [outcome 5](#5-when-a-check-passes-i-can-tell-how-much-it-really-tested).
2. **If a type holds an `Int`, its generated test hardly ever checks that equal values have equal hashes.** The numbers come from every possible `Int`, so two equal values don't turn up. Someone who writes `==` by hand and forgets the hash isn't told. *Decision first:* should these tests also draw numbers that are close together, or only say that the law was never tested? *Drawing closer numbers is medium: one place picks the numbers, and another writes the test.* [Issue 178](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/178) is about the second answer, [outcome 5](#5-when-a-check-passes-i-can-tell-how-much-it-really-tested).
3. **In the version that people install, an ordinary kind of type stops all their tests from building.** After discovery with 4.16.0, a type that is `Codable` but not `Equatable` does this, though the README says that it is skipped. *Fix, small: a release. The code is already on `main`, so the notes and the version are what is left.* If the first item is fixed soon, the same release can carry it. [Issue 244](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/244), [outcome 8](#8-i-can-add-the-package-and-keep-it-up-to-date-without-trouble).
4. **On `main`, other types still stop all the tests from building.** Three ordinary kinds do: one with a property whose type comes from another module, a generic type, and a class that isn't `Sendable`. No test in that target runs until the user finds a way round each one, mostly by leaving its test out. *Fix, medium: three causes, in different parts of discovery. The class needs the least: one condition, and the reason it gives.* Issues [149](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/149), [123](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/123) and [126](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/126), [outcome 2](#2-i-get-checks-for-my-types-without-writing-each-one-by-hand-and-im-told-what-is-still-unchecked).
5. **If an app is an Xcode project, nothing writes checks for the app's own types.** The macro stops a macOS app at launch, so the README sends people to discovery, or to calls by hand. But discovery reads only Swift packages, and the README doesn't say that this leaves such an app out. *Decision first:* should discovery read Xcode projects, should the macro work on an app's own types, or should the README say to write these checks by hand? The size depends on the answer. [Issue 236](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/236) is about the macro, [outcome 2](#2-i-get-checks-for-my-types-without-writing-each-one-by-hand-and-im-told-what-is-still-unchecked).

## 1. When my type breaks a promise of its Swift protocols, I find out before my users do

- **Features:** [equality_and_ordering](Features/laws/equality_and_ordering.feature), [codable](Features/laws/codable.feature), [collections](Features/laws/collections.feature), [numbers](Features/laws/numbers.feature) and [inherited_laws](Features/kit/inherited_laws.feature).
- **Not met:** on Swift 6.3 and later, a type that loses a field when it is encoded and decoded still passes its test. By default the Codable law [only prints a warning](../README.md#strictness-tiers). With `enforcement: .strict` the test fails.
- **Gaps:** [the README's table](../README.md#what-it-covers) lists more laws than the scenarios show at work. None shows these:
  - catching an integer type with wrong multiplication, division or bitwise operations, or that doesn't report overflow;
  - catching a wrong `advanced(by:)` or `distance(to:)`, or a wrong swap;
  - anything in the [opt-in products](../README.md#what-it-covers) for swift-collections, `Complex` and swift-syntax.
- **Open question:** should the check of an integer type [also check its `==`, hash and `<`](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/169)? Today you have to call those checks yourself.
- **Met when:** someone breaks a promise in one of their own types, and a test fails before the change ships. Not measured.
  - The nearest evidence: on 12 types from other packages, Foundation and the standard library, the checks found [one real departure from the laws](../Validation/FINDINGS.md#pass-2-law-checks-against-external-code), in `BigUInt`. Outcome 6 has the rest of that run.
  - A search of about 6,400 commit messages in five packages found [one past bug that broke a law](../Validation/FINDINGS.md#pass-3-git-archaeology). No public API reached it, so the checks couldn't have caught it.

## 2. I get checks for my types without writing each one by hand, and I'm told what is still unchecked

- **Features:** [command](Features/discovery/command.feature), [which_checks](Features/discovery/which_checks.feature), [generators](Features/discovery/generators.feature), [no_generator](Features/discovery/no_generator.feature), [type_names](Features/discovery/type_names.feature), [skipped_types](Features/discovery/skipped_types.feature), [regeneration](Features/discovery/regeneration.feature), [missing_conformances](Features/advisory/missing_conformances.feature) and [round_trips](Features/advisory/round_trips.feature).
  - All but one, regeneration, have unfinished scenarios. In missing_conformances, half are.
- **Mismatches:**
  - The file that discovery writes can fail to compile for [more reasons than the README lists](../README.md#3-whole-module-discovery-swift-package-plugin), such as a property [whose type comes from another module](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/149), or a class [that isn't `Sendable`](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/126). Both were tried, and so was a [generic type](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/123), which the README does list. Each stopped the whole test target from building, until its test was [marked to be left out](../README.md#3-whole-module-discovery-swift-package-plugin). For the first, naming the other module with `--extra-import` was enough when its type had a public `init`.
  - A protocol written as `Swift.Hashable` or `Hashable & Codable` [gets no check](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/124), and the file says that the type has nothing to check.
  - `--advisory` can tell a type to adopt a protocol [that it already has](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/151), and call that high confidence.
- **Not met:**
  - The macro is [only for types declared in a test target](../README.md#installation), because an app that links it stops at launch on macOS ([#236](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/236)). That leaves discovery, which works only on a target of a Swift package, though the README offers it for [the types your app already has](../README.md#3-whole-module-discovery-swift-package-plugin). So for types in an Xcode project's app target, you write each check by hand. The stop at launch was tried. That discovery can't read an Xcode project comes from its code, and wasn't tried in Xcode.
  - `Strideable`, `IteratorProtocol` and `CaseIterable` [never get a check written for them](../README.md#status), and neither does an enum's raw value. If the type has another check, the file doesn't say that one is missing.
  - A type or conformance added after the last run has no check until you run discovery again, and nothing says that the file is out of date.
- **Gap:** running [the discovery command](../README.md#3-whole-module-discovery-swift-package-plugin) through Swift Package Manager, as a user does. The scenarios call the tool behind it. Tried by hand on small packages, the command worked.
- **Open question:** should discovery check, or at least report, a type [inside `#if`](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/131)? Today it is left out without a word.
- **Met when:** one command gives a check for every conformance the package knows, in a file that compiles once you have written the generators it asks for, and lists whatever it left out.
  - In October 2026, on four open-source packages, discovery [wrote 82 checks](../Validation/FINDINGS.md#pass-1-discovery-scan). 29 of them needed a generator written by hand. The checks weren't run.

## 3. I also find out when my code breaks a promise that no Swift protocol states, such as how it merges, copies or sorts

- **Features:** [algebra](Features/laws/algebra.feature), [value_semantics](Features/laws/value_semantics.feature), [interaction_invariants](Features/laws/interaction_invariants.feature), [comparators](Features/kit/comparators.feature), [lifetime](Features/async/lifetime.feature) and [job_orders](Features/async/job_orders.feature).
- **Mismatches:**
  - An app's actions that carry a value, such as `select(Int)`, [can't be drawn from a generator](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/203), though the doc comments tell you to write one.
  - An async operator that starts work on the real clock and leaves it running [can pass](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/117), though the release notes say that such work [is reported](../docs/releases/v4.14.0.md).
- **Not met:** by default the async check runs an operator's tasks in one fixed order, so it can miss a bug that shows only in another. [`scheduling: .seeded`](Features/async/job_orders.feature) tries random orders and finds more of them, but the README doesn't mention that option.
- **Gaps:**
  - catching a wrong inverse in a [`Group`](../README.md#what-it-covers), or a `Ring` whose two operations don't fit together;
  - the ready-made laws for [swift-async-algorithms' operators](../README.md#what-it-covers).
- **Open question:** should the check of a class's `copy()` notice that [`makeProbe()` returns the same object each time](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/201)? Today a copy that shares its data with the original can then pass.
- **Met when:** a wrong merge, a shared copy, a broken app rule, a bad sort order or an operator that doesn't clean up fails a test. Measured on real code only for async operators.
  - In the tests of another project, the async laws [caught a bug in postgres-nio](../docs/releases/v4.14.0.md) and, with random task orders, one in supabase-swift. Both are real bugs that already had a pull request, not new finds. The raw results aren't in this repository.

## 4. When a check fails, I can see what is wrong and make it fail again until I have fixed it

- **Features:** [replay](Features/kit/replay.feature).
- **Not met:**
  - To run a failure again, you [pass its seed](../README.md#confidence-reporting) to the check, but a test that the macro or discovery wrote [has no place for one](Features/discovery/regeneration.feature). You have to copy the check into a test of your own.
  - If your code crashes during a check, nothing names the law, the values or the seed.
  - The check of an async operator can blame the wrong thing: it says that the operator's `next()` never returned, when it did and [another of its tasks kept running](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/206).
- **Gap:** that the error a check throws also holds [the laws that didn't fail](../README.md#confidence-reporting), in `allResults`.
- **Open questions:** should replaying a seed [notice that your generator or the package has changed](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/168)? Should a failing list of app actions [be shortened](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/199)?
- **Met when:** from the error alone, someone can name the broken law and the values, and make the same failure happen again until the code is fixed. Not measured.

## 5. When a check passes, I can tell how much it really tested

- **Features:** [equal_values](Features/kit/equal_values.feature), [bounded_spaces](Features/kit/bounded_spaces.feature) and [carriers](Features/kit/carriers.feature). tiers_and_enforcement, under outcome 6, also shows that a check with no trials fails.
- **Mismatch:** a property written without its type, as in `var retries = 3`, [is never varied](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/138), though the README promises [a value for each stored property](../README.md#generators). A generated test can pass after trying one value. Tried with an `==` that holds in only one direction: the test passed, and with `var retries: Int = 3` it failed on the first trial.
- **Not met:** a check that passes prints nothing about what it tried, and generated tests throw the results away. So a green run looks the same whether a law was tested or not. Only the checks of a sort order warn about a law that never was.
  - Unless a type also does arithmetic, the generated test of one that holds an `Int` hardly ever gets two equal values, so it doesn't test that they have equal hashes. The README says to [write a `gen()`](../README.md#generators) for such a type, but the generated file doesn't.
    - Tried with [the README's own example](../README.md#laws-that-need-equal-values) of a wrong hash: none of 100 runs caught it, and no trial drew two equal values. With the smaller numbers that a type with arithmetic gets, 54 of 100 runs did. When each value was also compared with the 32 before it, all 100 did.
    - That isn't enough for every type. Tried with one whose `==` compares only an `Int` id and whose hash also uses a name, the same three ways caught it in 0, 1 and 21 of 100 runs.
- **Gap:** asking an Equatable or Hashable check to record [what kinds of values it drew](../docs/Protocols/SwiftPropertyLaws%20PRD.md#46-confidence-reporting), such as negative or empty ones.
- **Open questions:** should a law [that never got the equal values it needs](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/178) pass without a word? Should a check [over an empty list](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/175) pass?
- **Met when:** after a green run, someone can say how many cases each law was really tried on, and spot one that tested nothing. Not measured.
  - Why it matters: with a made-up type whose `==` and hash disagree, the default 1,000 trials [caught the mistake in 7% of runs](../README.md#laws-that-need-equal-values) when values came from a wide range, and in all of them from a narrower one.

## 6. Correct code doesn't fail my tests, and I decide which broken rules do

- **Features:** [suppressions](Features/kit/suppressions.feature) and [tiers_and_enforcement](Features/kit/tiers_and_enforcement.feature).
- **Not met:**
  - In a generated test you can't [accept one broken law](../README.md#suppressions) or ask for strict enforcement. Discovery lets you leave out the whole test, and the macro doesn't.
  - If a type's values follow a rule that its `init` doesn't state, such as a percentage from 0 to 100, a generated test can fail for values the type never holds. It needs [a `gen()` of its own](../README.md#generators).
  - Before Swift 6.3, a law that should only warn [marks the test as failed](../README.md#strictness-tiers).
- **Gap:** that a budget of no trials [still fails a law you marked as an intentional violation](../README.md#suppressions).
- **Open questions:** should the package say when [a suppression does nothing](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/167)? Should these pass: an array of numbers [that holds a NaN](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/189), and an async operator [that is slow or runs on a timer](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/116)?
- **Met when:** a test fails only for a mistake or for a rule you chose to enforce, and each exception you make is still needed.
  - On 12 types from other packages, Foundation and the standard library, [ten needed no exceptions](../Validation/FINDINGS.md#pass-2-law-checks-against-external-code). Two needed seven laws excused: two that `BigUInt` really breaks, and five for rounding in `Complex`. The maintainer chose the types.

## 7. Checking all my types doesn't slow down or stop the rest of my tests

The docs promise only parts of this. The check of an async operator stops one that never finishes. Discovery leaves out [some types that it can't check](../README.md#3-whole-module-discovery-swift-package-plugin), gives the reason, and still writes tests for the rest.

- **Features:** [virtual_time](Features/async/virtual_time.feature).
- **Not met:**
  - One type that discovery [can't make values for](../README.md#generators) stops the whole test target from building, until you write its `gen()` or leave its test out.
  - If one type's code crashes during a check, the whole test run ends, and the checks still to come give no result.
  - Generated tests always run 1,000 trials for each law, with no way to ask for fewer.
- **Met when:** the checks for all of a project's types add little to the time its tests take, and a type that can't be checked costs only its own result. Not measured on a real project.
  - In October 2026, all of `Hashable`'s laws at 1,000 trials took [6 ms of CPU time for `Int`](../CLAUDE.md#repository-state), and 2.9 s for a made-up type whose `==` sorts 100 elements.

## 8. I can add the package and keep it up to date without trouble

- **Features:** none.
- **Mismatch:** the README tells you to install 4.16.0, and [five things it describes](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/244) aren't in that version. The one that hurts most: it says that discovery [skips a type that is `Codable` but not `Equatable`](../README.md#3-whole-module-discovery-swift-package-plugin). Tried with 4.16.0, such a type gets a test that doesn't compile, so the whole test target stops building. On `main` it is skipped.
- **Not met:**
  - Every project that adds the package also downloads [three packages that only the optional products need](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/112).
  - A minor update can make a check that passed fail. The [4.16.0 notes](../docs/releases/v4.16.0.md) warn of this, but the README's install line allows any later 4.x version, so you can get an update without having read its notes.
  - Versions 4.0.0 to 4.13.0 have no notes in [docs/releases](../docs/releases), so someone who updates from a version before 4.13.0 can't read there everything that changed.
- **Gap:** [the install steps and the minimum of Swift 6.1](../README.md#installation). 4.16.0 [wasn't run on Swift 6.1 or 6.2](../docs/releases/v4.16.0.md).
- **Open question:** [what goes into the next major version](https://github.com/Joseph-Cursio/SwiftPropertyLaws/issues/212), which could change calls that you have written.
- **Met when:** someone follows the README to a first passing check in their own project, and a later minor update brings no build error, and no new failure unless their code has a mistake. Not measured.
