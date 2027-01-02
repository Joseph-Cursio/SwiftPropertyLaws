# Specs: living documentation

What SwiftPropertyLaws does, written as Gherkin scenarios that run as tests, so the documentation can't quietly become wrong. Each scenario gives a type, a source file or an async operator, and says exactly what the package makes of it.

**Status: executed by `swift test`.** Every scenario is a test case of the `LawSpecs` target, and the CI workflow, which is started by hand, runs them in a step of their own. Where the package falls short of its own documentation, the scenario says what should happen and is tagged `@wip`, with a link to its issue. A file that doesn't parse fails the run, naming its file and line, rather than being left out.

## Running them

```
swift test --filter '^LawSpecs\.'      # the scenarios, and the tests of their steps
```

Each scenario's test case is named by its file, line and name; an outline's line is its example row's. A failure says which step failed and why, and points at the step's line in the `.feature` file, so Xcode opens the feature there. A step no definition matches fails too, with the definition to write, and so does a scenario with no steps.

A run that passes reports many known issues. They are the `@wip` scenarios, and the warnings the kit gives in the scenarios about warnings.

## Layout

```
Specs/
  README.md     this file
  STEPS.md      the step vocabulary: every phrase a feature may use, and what it does
  OUTCOMES.md   what users should be able to do, the features behind each outcome, and what is missing
  Features/
    discovery/  what the macro and `swift package propertylawcheck discover` write, and what they leave out
      which_checks.feature     which checks a type gets for the protocols it declares
      skipped_types.feature    the types that get no suite, and the reason given
      generators.feature       what a generated test draws its values from
      no_generator.feature     why a type gets no generator
      type_names.feature       which type a name in a declaration means
      regeneration.feature     what a second run keeps
      command.feature          what the command prints
    advisory/   what `--advisory` suggests
      missing_conformances.feature
      round_trips.feature
    kit/        how a law check reports, whatever the law
      tiers_and_enforcement.feature   which failures throw and which only warn
      suppressions.feature            accepting a law your type doesn't keep
      replay.feature                  running a failure again
      inherited_laws.feature          the laws of the protocols a protocol refines
      equal_values.feature            laws that test nothing until two values are equal
      bounded_spaces.feature          trying every case of a small space
      carriers.feature                running a whole suite once for each value of a list
      comparators.feature             checking a comparator you pass to `sorted(by:)`
    laws/       what the laws of each protocol catch, and what they let through
      equality_and_ordering.feature
      codable.feature
      collections.feature
      numbers.feature
      algebra.feature                 `Semigroup` to `Ring`
      interaction_invariants.feature  rules an app's state must never break
      value_semantics.feature         `ValueSemantic`, `DefensiveCopy` and `StableIdentity`
    async/      the laws of AsyncSequence operators, and async tests of your own, on a simulated clock
      lifetime.feature
      job_orders.feature
      virtual_time.feature
      own_tests.feature               `withJobOrders`: your own async test in many orders
  LawSpecs/     the LawSpecs target: the step definitions, their own tests, and the tests that run every feature
```

The parser and runner are [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin)'s, not Cucumber's: a package with no dependencies of its own, which only the `LawSpecs` target uses. It reads English keywords only, and its step phrases are a subset of Cucumber Expressions (STEPS.md says which). It is stricter than Cucumber wherever a slip would let a scenario pass having checked nothing: a scenario with no steps fails, and an outline needs at least one example row.

[OUTCOMES.md](OUTCOMES.md) groups the features by what they let a user do, and says what is missing. A new feature has to be added there: `OutcomesPageTests` fails if the page leaves one out.

## Reading a feature

- A `Rule:` groups the scenarios that show one rule.
- A comment says where the docs say otherwise, or what the scenarios leave out.
- `@wip` marks a scenario that isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off.
- `@undecided` marks a scenario that states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other.

Every `@wip` and `@undecided` scenario has the link to its GitHub issue on the line above the tag. To list them:

```
grep -rn -B1 -A1 -E '@(wip|undecided)$' Specs/Features
```

A type or a call shown in a feature about the kit is compiled code: `LawSpecs/Fixtures` holds the same text, and the step fails when the two differ.

## What has no scenario yet

- The opt-in products `PropertyLawCollections`, `PropertyLawComplex` and `PropertyLawSyntax`, and the laws of the timed and clock-free async operators.
- Some laws of the standard library's protocols. The features show what each group of laws catches, not every law; the [PRD](../docs/Protocols/SwiftPropertyLaws%20PRD.md) (§4.3) lists them all.
- `@Discoverable(group:)` as compiled code, and the discovery command run through SwiftPM. The scenarios call the tool the plugin calls.

The features say what the package does today. Why it does so is in the PRD.
