# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps describe what a user sees (a check discovery writes, a law that fails, the counterexample), never how the package is built.

The step definitions are in `LawSpecs/LawSteps.swift` and its extensions (`LawSteps+<Area>.swift`), exactly the phrases below. `LawSpecs/StepsDocumentTests.swift` fails when this list and the definitions differ. The state a scenario builds up is in `LawSpecs/LawWorld.swift`. `LawSpecs/LawStepsTests.swift` and its extensions run each step against a scenario that says something false, so a check that stopped checking would fail there. Each scenario gets a world of its own, so scenarios run in parallel.

A phrase is literal text with four parameters: `{int}`, `{float}`, `{word}` (anything up to whitespace) and `{string}` (in double or single quotes, which the value leaves out). That is SwiftGherkin's subset of Cucumber Expressions: `(s)` and `/` are literal, not optional text or alternatives, and `\{` stands for a brace. A phrase matches a step's whole text, whatever its keyword. A step two phrases match fails as ambiguous.

**Code in a feature is code that runs.** The kit's checks need compiled types, so a type, an operator or a call shown in a feature is also compiled in `LawSpecs/Fixtures`. The step compares the two word for word, and fails when they differ. For discovery and the macros the code in the feature is the input itself.

## Steps for more than one part

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given the source file:` and a doc string | A Swift file of the target `Demo`. Code that doesn't parse fails, since the tool would read less than the scenario shows. | Written as `Sources/Demo/Demo.swift`, in a package of the scenario's own. |
| `Given the source file {string}:` and a doc string | The same, in a file of that name, for a scenario with more than one. Two of one name fail. | Written under `Sources/Demo`. |
| `Given the target depends on the module {word}, which has the source file:` and a doc string | A file of a module the target depends on. | Passed with `--context-files`, as the plugin passes a dependency's sources. |
| `Given the type:` and a doc string | The type whose laws are checked. The code shown must be a fixture's own source, line for line, so a feature can't show one type and check another. | The `KitFixture` of that name, from `LawSpecs/Fixtures`. |
| `Given values made from random numbers from {int} to {int}` | Each trial makes its values from numbers drawn from that range. The seed is fixed, so every run draws the same. | `Gen<Int>.int(in:)`, mapped to the type, with `KitWorld.seed`. |
| `Given a value made from every number from {int} to {int}` | One value for each number, and every pair and triple of them is tried. | `Every.elements`, passed as `overEvery:`. |
| `Given a budget of {int} trials` | How many trials each law gets. Without it, the kit's default of 1,000. | `TrialBudget.custom(trials:)`. |
| `Given strict enforcement` | Every law that fails throws, whatever its tier. | `EnforcementMode.strict`. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the {word} laws are checked` | The check for that protocol, inherited laws included. The fixture must have one. | The kit's `check…PropertyLaws` function. |
| `When the {word} laws are checked without the inherited ones` | The same, for the protocol's own laws only. | The same, with `laws: .ownOnly`. |

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then discovery writes these checks:` and a table with a `type` and a `checks` column | Every law check in the generated file, by type, in the file's order, and no other. | `PropertyLawDiscoveryTool.run`, then the calls read back from the file it wrote. |
| `Then discovery writes no check` | None in the generated file. A scenario with no source file fails, and so does one in which discovery finds no type. | The same. |
| `Then the check throws, naming these laws:` and a table with a `law` and a `tier` column | Every law in the `PropertyLawViolation` it threw, in order. Any other error fails. | `PropertyLawViolation.results`. |
| `Then the check throws nothing` | No error at all. | The same. |
| `Then no law is warned about` | None recorded. A check that refused to run fails. | The same. |
| `Then the counterexample to {string} is {string}` | The whole counterexample the kit gives for that law. | `CheckResult.counterexample`. |
| `Then the counterexample to {string} mentions {string}` | Part of it, where the rest holds something no two runs share, such as a hash value. | The same. |

## Which checks discovery writes

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given a type that declares {string}` | A type named `Sample` with these protocols after its colon, separated by commas, and nothing else. A name the kit doesn't know fails, so a slip can't pass for a protocol without a check. | `struct Sample: … {}`, given to both the macro and discovery. |
| `Given the type declared as:` and a doc string | One type, which `@PropertyLawSuite` is attached to and which is also the target's file `Demo.swift`. Anything beside the type fails, since the macro would not see it. | Kept for the later steps. |
| `Given discovery has run` | Discovery has written the generated file for the source files so far. | `PropertyLawDiscoveryTool.run`. |
| `Given discovery is asked for the extra import {word}` | The option `--extra-import` with that module. | Added to the arguments of `PropertyLawDiscoveryTool.run`. |

### When

These need `Given discovery has run` first.

| Phrase | Means | Step definition |
|---|---|---|
| `When the line {string} is added above the test {word}` | The reader edits the generated file by hand. There must be a test of that name. | The file on disk, changed. |
| `When the line {string} is added at the end of the generated file` | The same, as the last line. | The same. |
| `When the line {string} in the generated file is changed to {string}` | The same. There must be exactly one such line, whatever its indentation, and the edit must change something. | The same. |
| `When the target gains the source file {string}:` and a doc string | A new file in the target. | Written to disk with the next run. |
| `When discovery runs again` | The same command again, over the files as they now are. | `PropertyLawDiscoveryTool.run`. The later steps look at this run. After an edit by hand, the steps about the generated file fail until discovery has run again. |

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then the macro and discovery both write the checks {string}` | All the checks each of them writes for the scenario's type, in order, or `none`. It fails if either differs, or if they check different types. | The calls to `check…PropertyLaws` in the expansion of `PropertyLawSuiteMacro` and in the generated file. |
| `Then the macro writes no check, and warns {string}` | `@PropertyLawSuite` writes nothing and gives one warning, which starts with these words. | The expansion and its diagnostics. |
| `Then discovery skips these types:` and a table with a `type` and a `reason` column | Every type left out, in order, with the reason in full. The header of the generated file and the printed summary must agree. | The lists under `Detected but skipped` in both. |
| `Then discovery skips no type` | Neither lists any. A target in which discovery finds no type at all fails. | The same. |
| `Then the generated file names only the types {string}` | Every type that has a suite, has a comment instead of one, or is listed as skipped, separated by commas and in the file's order. | The comment above each suite, and the header. |
| `Then the generated file is:` and a doc string | The whole file, character by character. Paths are given from the package's root. | The generated file. |
| `Then the generated file has these lines together:` and a doc string | These lines, whole and one after the other, somewhere in the file. | The same. |
| `Then no line of the generated file has {string}` | These words are nowhere in the file. A file without a test fails. | The same. |
| `Then the generated file imports:` and a doc string | Every import, in order. | The lines that start with `import` or `@testable import`. |
| `Then the generated file is the same as before` | The last run wrote exactly what the run before it wrote. There must have been two, and the file must have a test. | The generated files of the last two runs. |

## Generators

### Then

"Discovery" is `swift package propertylawcheck discover` over all the scenario's files. "The macro" is `@PropertyLawSuite` on that one type, given its declaration and nothing else, as the compiler gives it. It works only on a type at the top level of a file.

| Phrase | Means | Step definition |
|---|---|---|
| `Then discovery and the macro both make {word} from:` and a doc string | The generator that the type's tests draw from, the `using:` argument. Spaces and line breaks don't count. It fails if either writes something else, writes no check of the type, or marks the line as one that won't compile. | `GeneratorWriter.generator`: `PropertyLawDiscoveryTool.run`, and `PropertyLawSuiteMacro`'s expansion. |
| `Then discovery makes {word} from:` and a doc string | The same, of discovery alone. | The same. |
| `Then the macro makes {word} from:` and a doc string | The same, of the macro alone. | The same. |
| `Then neither discovery nor the macro makes every {word} the same` | Neither draws the type from `Gen.always`, which gives one value every time. A type that gets no generator passes. One with no check fails. | The same. |
| `Then what discovery makes {word} from uses no undeclared variable` | The generator is one expression, so a variable in it, but for a closure's `$0`, has no declaration the test can see. A type that gets no generator passes. One with no check fails. | `GeneratorNames`, over the generator. |
| `Then neither discovery nor the macro can make {word}` | Both write the type's tests with a `gen()` that doesn't exist, marked by a comment that says the line won't compile. Your own `gen()` has no such comment, so it fails. | The same: `GeneratorWriter.Written.isMissing`. |
| `Then discovery can't make {word}` | The same, of discovery alone. | The same. |
| `Then the macro can't make {word}` | The same, of the macro alone. | The same. |
| `Then the macro's warning about {word} says {string}` | A warning of the macro on that type holds these words, exactly as written. | The diagnostics of the expansion. |
| `Then discovery's summary says:` and a doc string | These lines are in what discovery prints, together and in this order. Indentation doesn't count. | The standard output of `PropertyLawDiscoveryTool.run`. |
| `Then the line for {word} that discovery and the macro both write is:` and a doc string | The whole `using:` line of the type's one test, with its comment. | The generated file, and the macro's expansion. |
| `Then the generated file declares every function its generators call` | Every function called by its bare name, but for `zip` and the law checks, is declared in the file. It fails if no such function is called. | `GeneratorNames`, over the generated file. |

## Advice and the command

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given a generated file from before, with these lines:` and a doc string | The file an earlier run wrote, with only the lines that matter. The next run reads its suppression markers and replaces it. | Writes the text to `DiscoveryWorld.outputPath`, before the tool runs. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When discovery runs with {string}` | The command runs with these flags after `--target Demo`, on the files as they are. The flags replace those of the run before. One the command doesn't take fails, and so does a run with no source file. A file name is a path in the package. `--output` isn't for this step: the file goes to its default place. | `ParsedArguments` reads the flags, as the plugin does, then `PropertyLawDiscoveryTool.run` gets them. |
| `When the command is {string}` | What follows `swift package`, from `propertylawcheck` on, for a scenario about a command that can't be read. Nothing runs. | Kept for `Then it stops with the error {string}`. |

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then discovery prints this advice:` and a doc string | All of standard error, line for line. | `DiscoveryRun.standardError`. |
| `Then discovery prints no advice` | Standard error is empty. A run without `--advisory` or `--advisory-min` fails, since nobody asked. | The same. |
| `Then discovery suggests these conformances:` and a table with a `type`, a `defines` and a `protocol` column | Every missing-conformance note, in order. **defines** is the member the note names, as printed. A run without `--advisory` fails. | `AdviceNotes`, read back from standard error. A line it can't read fails. |
| `Then discovery suggests no conformance` | No such note. A run without `--advisory` fails. | The same. |
| `Then discovery suggests these round trips:` and a table with an `in`, a `property` and a `confidence` column | Every round-trip note, in order. **in** is the type the functions belong to, or `<module>` for free functions. **property** is what the note says to assert. **confidence** is `high`, `medium` or `low`. A run without `--advisory` fails. | The same. |
| `Then discovery suggests no round trip` | No such note. A run without `--advisory` fails. | The same. |
| `Then the generated file is the one it writes without {string}` | Leaving these flags out gives the same file, to the byte. Flags that discovery has not run with fail. | Runs the tool again without them, and compares. |
| `Then discovery prints this summary:` and a doc string | All of standard output, line for line. Paths start at the package. | `DiscoveryRun.standardOutput`. |
| `Then the summary has the line {string}` | One whole line of it, without the spaces it starts with. | The same. |
| ``Then the summary lists these types as needing a `gen()`:`` and a table with a `type` column | Every type under `types needing manual gen()`, in order. Above 25 the summary names none, and the step fails. | The names under that line. |
| `Then the generated file still has these suppression markers:` and a table with a `marker` column | Every `// property-law-suppress:` marker in the new file, in order. | `DiscoveryRun.generated`. |
| `Then the file {string} is:` and a doc string | All of a file of the package once discovery has run, line for line. One that doesn't exist fails. | `DiscoveryWorld.read`. |
| `Then there is no file {string}` | Discovery has run, and has not written it. | The same. |
| `Then it stops with the error {string}` | The whole message about the mistake. A command that can be read fails. So does one with another subcommand or no `--target`: only `plugin.swift` refuses those, and no test can run it. | `AdvisoryWorld.refusal`: `ParsedArguments`, as the plugin reads the command, then `ToolInvocation`, as the tool reads what the plugin passes on. |

## Tiers, suppressions, replay and inherited laws

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given the law {string} is skipped because {string}` | The options hold `.skip` for that law, with that reason. The name is the one results give, `<protocol>.<law>`; it needn't be a law the kit has. | `LawSteps.defineSuppressionSteps` |
| `Given the law {string} is an intentional violation because {string}` | The options hold `.intentionalViolation` for it. | The same. |
| `Given no seed is chosen` | The options hold no seed, so each run draws other values. Every other scenario starts from `KitWorld.seed`. | `LawSteps.defineRecordedSetup` |
| `Given the seed is all zeros` | The options hold a seed whose four numbers are all 0. | The same. |
| `Given the seed was recorded with another backend` | `expectedReplayEnvironment` is this environment, but for the backend. | The same. |
| `Given the seed was recorded with another Swift version` | The same, but for the Swift version. | The same. |
| `Given the replay accepts any backend` | `replayRelaxation` is `.matchSwiftVersionOnly`. | The same. |
| `Given the replay accepts any Swift version` | `replayRelaxation` is `.matchBackendOnly`. | The same. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the {word} laws are checked on the standard type {word}` | `checkHashablePropertyLaws` runs on a type of the standard library that keeps its laws. `StandardChecks` lists the checks there are. | `LawSteps.defineStandardTypeSteps` |
| `When the {word} laws are checked on the standard type {word} without the inherited ones` | The same with `laws: .ownOnly`. | The same. |
| `When the {word} laws are checked again with the seed the error gives` | The check runs a second time, with the seed read from the text of the first run's error. | `LawSteps.defineReplaySteps` |
| `When the {word} laws are checked again with the seed and environment the error gives, on values made from random numbers from {int} to {int}` | The same, with the failed law's environment as `expectedReplayEnvironment`, and with another generator. | The same. |
| `When the {word} laws are checked, trying smaller numbers after a failure` | `checkEquatablePropertyLaws` runs with a `shrink:` that tries numbers nearer to 0. `ShrinkingChecks` lists the types that have one. | `LawSteps.defineShrinkSteps` |

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then the check returns these results:` | The check threw nothing, and returned exactly these results in this order. A result is `passed`, `failed`, `skipped: <reason>` or `expected violation: <reason>`. | `LawSteps.defineResultSteps` |
| `Then the law {string} ran {int} trials` | The `trials` of that law's one result. | The same. |
| `Then the condition of {string} held in {int} of {int} trials` | The `applications` and `trials` of the result of a law that says "if ..., then ...". It fails for a law that has no condition. | The same. |
| `Then the report on {string} reads:` | What the thrown error says about that law, word for word. | `LawSteps.defineReportSteps` |
| `Then the report on {string} doesn't mention {string}` | The error has a report on that law, without those words. | The same. |
| `Then the check only warns about these laws:` | It threw nothing, and recorded exactly these laws with Swift Testing, once for each row, with their tiers. Before Swift 6.3 they are recorded as errors. | `LawSteps.defineWarningSteps` |
| `Then the check also warns about these laws:` | The same, for a check that did throw for other laws. | The same. |
| `Then the laws checked are {string}` | How many laws of each protocol the results are for, in the order they ran. It fails if a law ran twice. | `LawSteps.defineStandardTypeSteps` |
| `Then the law {string} fails as it did before, in the same trial` | In both runs the law failed, with the same counterexample after the same number of trials. | `LawSteps.defineReplaySteps` |
| `Then the check refuses to run, as these differ: {string}` | It threw `ReplayEnvironmentMismatch`, whose text names exactly these fields. | The same. |
| `Then the first counterexample to {string} was {string}` | The result's `shrunkFrom`: what failed before smaller values were tried. | `LawSteps.defineShrinkSteps` |

## Bounded spaces, carriers, comparators and equal values

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given the space:` and a doc string | A bounded space, as the code that makes it. The same text must be compiled in `Fixtures/InputCode.swift`, or the step fails. A scenario has at most one. | `ShownCode.matching`, which reads the text of each closure in `InputCode.spaces` from its source file and runs the one that matches. |
| `Given every pair of draws compared` | The laws that need equal values compare each value drawn with every other one, not only those of one trial. For the steps that check a type's laws. A second pairing fails. | `LawCheckOptions.equalValuePairing = .everyPairOfDraws`. |
| `Given each draw compared with the {int} before it` | The same, with only that many of the draws before it. The number is at least 1. | `LawCheckOptions.equalValuePairing = .recentDraws(window:)`. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When this check runs:` and a doc string | A call to the kit, as a test would write it. `seed` in it is the seed every scenario starts from. The same text must be compiled in one of the `Fixtures/InputCode+….swift` files, or the step fails. The code says its own values and options, so a budget, an enforcement, a seed, a pairing or numbers given before it fail the step, and so does a type the code doesn't use. | `ShownCode.matching` among `InputCode.checks`, run through `KitWorld.record`. |

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then its cases are, in order:` and a table with a `case` column | Every case of the space, as a failure would name it, from first to last. One left out fails, and so does a name that isn't of the value the case holds. | `Enumeration.address(of:)` of each index, compared with the value there. |
| `Then each law's result is:` and a table whose first column is `law` | One row for each law the check gave a result for, in order. One left out fails. If the check threw, it gives results only for the laws it threw for. The other columns are up to the scenario: **result** is `passes`, `fails`, `skipped` or `fails as expected` (the law was marked as an intentional violation); **tier** is `Strict`, `Conventional` or `Heuristic`; **trials** is how many ran; **covered** is `57 of 1024`, or `unknown` for values from a generator; **applied** is how often the law's condition held, or `always` if the kit counts none; **pairs compared** is a number, or `none` if each trial drew its own values. Any other column fails. | `CheckResult`: `protocolLaw`, `outcome`, `tier`, `trials`, `coverage`, `applications` and `pairedDraws`. |
| `Then the failure reads:` and a doc string | The kit's whole report on every law that failed, thrown for or not. No failure fails the step. | `PropertyLawViolation.description`. |
| `Then the failure gives the seed to replay it with` | The same report prints the seed of each law that failed. | The report has `Replay with seed:` and `CheckResult.seed`. |
| `Then the check stops with the error {string}` | It threw something other than a failed law, which reads so. | `String(describing:)` of the error. |

## The laws of the standard library's protocols

### Given

A scenario has at most one shown value. A second fails the step, and so do numbers a check would not use.

| Phrase | Means | Step definition |
|---|---|---|
| `Given the value:` and a doc string | A constant of a standard library type, as code. The text must be the one compiled in `Fixtures/LibraryValue+Shown.swift`. | The `LibraryValue` of that name, with the checks it can run. |
| `Given the codec {string}` | What the Codable round trip encodes with: `.json` (the default), `.binaryPlist`, `.minimal` or `JSON with ISO 8601 dates`. The last is not the kit's. It is one a user might write, and calls itself `JSON(iso8601)`. The type comes first, and must have a Codable round trip. | `CodableLawConfig.codec`. |
| `Given the round-trip mode {string}` | How the decoded value is compared, as the code writes it: `.strict` (the default), `.semantic(equivalent: isSame)`, with the `isSame` the type shows, or `.partial(fields: [\.name, \.text])`. The type comes first, and must have a Codable round trip. A field or an `isSame` it hasn't got fails the check. | `CodableLawConfig.mode`. |

A type that shows a `static let samples` is checked on those values: every one, pair and triple of them for the Hashable laws, and one of them at random in each trial for the others.

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the Codable round trip is checked` | The Codable law, on the type's `samples`, with the scenario's codec and mode. | `checkCodablePropertyLaws`. |
| `When the {word} laws are checked on {word}` | A protocol's laws and the inherited ones, on the shown value itself, by its name. | `check<Protocol>PropertyLaws`, with a generator that always gives that value. |
| `When the {word} laws are checked on {word} with elementSameResult: floatSameResult` | The same, comparing elements with the kit's `floatSameResult`, to which two NaNs are the same. | The same, with `elementSameResult:`. |
| `When the {word} laws are checked on the elements of {word}` | A protocol's laws and the inherited ones, on the elements of the shown array. | `check<Protocol>PropertyLaws`: a walk of the elements for Comparable, a random one each time for the others. |

### Then

A law is broken if the check threw for it or warned of it. Each law is reported once, so a law that is warned of twice fails these steps.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the broken laws are {string}` | The name of every broken law, separated by commas, in any order. It fails if none is. | `PropertyLawViolation.results` and the warnings. |
| `Then the broken laws are:` and a table with a `law`, a `tier` and a `the check` column | The same, with each law's tier and what the check did about it: `throws` or `warns`. The rows may be in any order. | The same. |
| `Then no law is broken` | The check gave results, threw nothing and warned of nothing. | The same. |
| `Then the near-misses are:` and a table with a `law` and a `near-miss` column | Every near-miss of every law that ran. One that many trials found is listed once. It fails if the table is empty. | `CheckResult.nearMisses`. |
| `Then a suppression can name every law that ran` | The kit has a `LawIdentifier` of its own for each, such as `.equatable(.symmetry)`. | `LawIdentifier.isKnownLawName` for each result. |

## The kit's own protocols

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given the guard:` and a doc string | The `StatefulGuard` that leaves actions out of the random sequences. As with `Given the type:`, the code must be the compiled one, word for word. A second guard fails the step. A check that takes no guard fails if there is one. | `KitDefinedWorld.showGuard`, which finds it in `KitFixtures`. `SequenceCheck` passes it as `statefulGuards:`. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the {word} laws are checked on random sequences of {int} to {int} actions` | The check of `InteractionInvariant` or `ActionIdempotenceInvariant`, with the type's own `initialState` and `reducer`. Each sequence has a length in the range, before the guard leaves any action out. An upper length of 0 fails the step, and so do numbers to make values from, which would go unused. | `checkInteractionInvariantPropertyLaws` or `checkActionIdempotenceInvariantPropertyLaws`, with `length:`. The type's entry in `SequenceCheck+All.swift` says which. |
| `When the {word} laws are checked on random sequences of {int} to {int} changes` | The check of `ValueSemantic`, `DefensiveCopy` or `StableIdentity`. A change is one of the type's `Mutation` cases. An upper length of 0 fails the step, and so do numbers to make values from. | `checkValueSemanticPropertyLaws`, `checkDefensiveCopyPropertyLaws` or `checkStableIdentityPropertyLaws`, with `length:`. |
| `When the {word} laws are checked on every sequence of up to {int} actions` | Every sequence is tried, the shortest first, the empty one included. The kit has this for `InteractionInvariant` with a reducer that isn't async, and it takes no guard. Anything else fails the step, and so do a length of 0 and numbers to make values from. | `checkInteractionInvariantPropertyLaws(overEverySequenceUpTo:)`. |
| `When the invariant is checked on any state, reachable or not` | Whether the invariant rejects any state at all, without running the reducer. The states are made from the scenario's random numbers. A guard fails the step. | `checkInvariantIsFalsifiable`, the type's `falsifiability` check. |
| `When @{word} is attached to:` and a doc string | What the macro makes of one declaration, in a target in Swift 6 mode: `InteractionInvariantTests`, `ValueSemanticTests`, `DefensiveCopyTests` or `StableIdentityTests`. Code that doesn't parse fails, and so do two declarations. The code isn't compiled, so it may leave out members. | `AttachedMacro`, which expands the macro and keeps what it wrote beside the declaration. |
| `When @{word} is attached in Swift {int} mode to:` and a doc string | The same, in a target in that mode. Any mode but 5 and 6 fails. | The same, with the mode in the `StaticBuildConfiguration` that the macro is given. |

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then every law holds in every case there is:` and a table with a `law` and a `cases` column | Every law that was checked, in order, and how many cases it was tried on. All of them must hold, and each must have been tried on every case: a random check fails the step. **cases** is the number of values, or of combinations of two or three of them, or of sequences. | `CheckResult.outcome` is `passed` and `CheckResult.coverage` is complete. **cases** is `coverage.spaceSize`. |
| `Then every law holds:` and a table with a `law` column | The same, for a check on random values or sequences: every law that was checked, in order, and all of them hold. | `CheckResult.outcome` is `passed`. |
| `Then at least one law fails` | For a mistake the kit should catch and doesn't yet, where nothing says which law will. A check that threw anything else fails the step. | Any `CheckResult.isViolation`, returned or thrown. |
| `Then the macro writes this test:` and a doc string | The whole code the macro wrote, and nothing to say about it. | `AttachedMacro.written`, and no `messages`. |
| `Then the macro writes these law checks:` and a table with a `type` and a `check` column | Every law check in the code the macro wrote, in order. **check** is a protocol: `ValueSemantic` for `checkValueSemanticPropertyLaws`. A warning or an error fails the step. | `GeneratedTest.tests(in:)` on `AttachedMacro.written`. |
| `Then the macro warns {string}, and writes these law checks:` and the same table | The same, but the macro must also say one thing, which holds these words. | The same, and the one of `messages`. |
| `Then the macro writes nothing, and says {string}` | No code, and one warning or error, which holds these words. | `AttachedMacro.written` is empty, and the one of `messages`. |

## Async operators

### Given

A scenario about async laws has one operator and one kind of source. A second of either fails the step.

| Phrase | Means | Step definition |
|---|---|---|
| `Given the operator:` and a doc string | A function or a type that turns the source into another `AsyncSequence`. A helper type may follow it. The code must be, word for word, what `Fixtures/KitFixtures+Async.swift` compiles, so the scenario can't show one operator and check another. | The `OperatorFixture` of that name. |
| `Given a source that yields {string}` | Every trial's source yields these whole numbers, such as `"1, 2"`, some milliseconds apart on the simulated clock. A failure is still shrunk, so its counterexample can show a shorter source. | `Gen.always`, as `using:`. |
| `Given sources of {int} to {int} random numbers` | Each trial's source yields that many random numbers from -100 to 100. | `Gen<Int>.int(in:).array(of:)`, as `using:`. |
| `Given the option scheduling is {string}` | `".fifo"`, the default, or `".seeded"`. Any other name fails. | `LawCheckOptions.scheduling`. |
| `Given the option threading is {string}` | `".splitAtHops"`, the default, or `".singleThreaded"`. Any other name fails. | `LawCheckOptions.threading`. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the operator is checked` | The five lifetime laws run on the operator, 100 trials each, from the specs' fixed seed. The steps every feature about law checks shares, such as `Then the check throws, naming these laws:`, then say what the check did. An operator whose work leaves the clock and comes back at once is checked again while a law reports a deadlock or passes, for a minute at most: on a busy machine the way back can take longer than the 100 ms they wait. | `checkAsyncLifetimePropertyLaws(for:using:options:applying:)`. |
| `When the operator is checked with each seed from {int} to {int}` | The same, once for each seed. Use it for a race, since which seed finds one depends on the compiler. | The same, with `Seed(stateA:stateB:stateC:stateD:)`, whose first number is the scenario's. |
| `When the first run that failed is replayed` | That run again, with its seed, its options and the environment its result recorded. No failed run fails the step. | `LawCheckOptions.expectedReplayEnvironment`. |
| `When the first run that failed is replayed with scheduling {string}` | The same, but with another `scheduling` option. | The same. |

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then these are all the laws checked, and they hold:` and a table with a `law` column | Every law the check ran, in order, and each of them passed. One left out fails. | `CheckResult.protocolLaw` and `outcome` of what the check returned. |
| `Then no run fails` | No law failed with any of the seeds. | No run threw a `PropertyLawViolation`. |
| `Then some runs fail, between them for just these laws:` and a table with a `law` column | At least one seed found a failure. The table lists every law that failed with any seed, and no other. It doesn't say which seeds. | The `results` of every `PropertyLawViolation` thrown. |
| `Then the report of the first run that failed mentions {string}` | The text a failing test would show holds these words. | `PropertyLawViolation.description`. |
| `Then the replay fails at the same trial, with the same counterexample` | The same laws failed, each after as many trials and with the same counterexample. | `CheckResult.trials` and `counterexample`. |
| `Then the replay is refused, because it runs in another environment` | It ran no trial. | It threw `ReplayEnvironmentMismatch`. |

## Your own async tests

A scenario about `withJobOrders` has one test body. A second fails the step.

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given the test body:` and a doc string | One function that takes the simulated clock, as the closure that you pass to `withJobOrders` does, and the types it uses. The code must be, word for word, what `Fixtures/KitFixtures+OwnTests.swift` compiles. | The `OwnTestFixture` of that name. |
| `Given the option allowsUnfinishedTasks is on` | A task that the body leaves waiting doesn't fail the test. | `allowsUnfinishedTasks: true`. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the test runs in the default order` | Once, in the order in which its tasks became ready. A body whose work leaves the simulation and comes back at once is run again while the message says that it got stuck, for a minute at most, as on a busy machine the way back can take longer than the 100 ms a run waits. | `withJobOrders(seeds: 0)`. |
| `When the test runs in the default order and {int} seeded ones` | The same, and then once for each seed from 1 to that number, up to the first that fails. | `withJobOrders(seeds:)`. |
| `When the seed in the message runs alone` | The order that the last message names, and no other. A message without a seed fails the step. | `withJobOrders(replaying:)`. |

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then the test passes` | The last run threw nothing, and no expectation in the body failed. | `withJobOrders` returned. It throws for an expectation that failed, too. |
| `Then the test fails with a message that mentions {string}` | The error that the last run threw holds these words. | The description of the error. |
| `Then it took less than {int} seconds` | Real time, for the last run. | `ContinuousClock`. |

## Tags

| Tag | Means |
|---|---|
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off. |

Any other tag is a note for the reader, and changes nothing.
