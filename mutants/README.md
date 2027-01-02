# Mutation / regression corpus (private)

A hand-authored mutant corpus for **sharpening the law kit itself** (Chapter 30
§30.4.4). Each mutant forces one law's property to always-true — so the law stops
detecting the very violation it exists to catch — and the corresponding
`PlantedBugs/` detection test (which expects that violation) fails. This is the
framework self-test gate, turned into a standing regression corpus. Not a scored
benchmark — no frozen answer key.

Each mutant is a reversible patch (`patches/<id>.patch`). The runner applies one,
builds, runs its named killer test via `swift test --filter`, checks the outcome,
and reverts.

## Run

```sh
mutants/run-mutants.sh                              # all mutants
mutants/run-mutants.sh semigroup-associativity-always-holds
```

Requires a clean working tree.

## The corpus (`manifest.json`)

| id | shape | expected | killer (planted-bug test) |
|---|---|---|---|
| `semigroup-associativity-always-holds` | law-detection | killed | `detectsNonAssociativeCombine` |
| `equatable-transitivity-always-holds` | law-detection | killed | `detectsNonTransitiveEquality` |
| `monoid-left-identity-always-holds` | law-detection | killed | `detectsBadLeftIdentity` |
| `equatable-symmetry-always-holds` | law-detection | killed | `detectsSymmetryOnlyEquality` |
| `comparable-irreflexivity-always-holds` | law-detection | killed | `detectsNonStrictLessThan` |
| `comparable-irreflexivity-stated-as-reflexive-lte` | law-detection | killed | `irreflexivityHoldsForNaN` |
| `integer-law-converts-a-zero-that-denies-it` | law-detection | killed | `aZeroThatSaysItIsNotZeroIsReported` |
| `integer-report-converts-a-zero-that-denies-it` | law-detection | killed | `aZeroThatSaysItIsNotZeroIsReported` |
| `integer-law-fails-an-honest-zero` | law-detection | killed | `theIntegersNextToZeroPassForDouble` |
| `integer-law-takes-one-for-a-fraction` | law-detection | killed | `theIntegersNextToZeroPassForDouble` |
| `collection-laws-read-a-fixed-number` | law-detection | killed | `aCorrectCollectionPassesAtAnySize` |
| `collection-laws-stop-at-the-count` | law-detection | killed | `anElementPastTheCountIsReported` |
| `collection-laws-ask-for-the-count-first` | law-detection | killed | `aCountThatRewindsTheIteratorsHidesNothing` |
| `collection-laws-believe-a-low-count` | law-detection | killed | `aCountThatIsTooLowIsNotBlamedOnTheIndices` |
| `round-trip-demands-the-original` | law-detection | killed | `charactersMayJoin` |
| `round-trip-counts-what-is-left` | law-detection | killed | `flagsMayPairUpAnew` |
| `round-trip-reports-elements-that-cancel-out` | law-detection | killed | `elementsMayCancelOut` |
| `round-trip-inserts-past-the-end` | law-detection | killed | `aRemovalThatLeavesTooLittleIsReported` |
| `round-trip-trusts-the-returned-element` | law-detection | killed | `theWrongCharacterReturnedWhereOthersJoinIsReported` |
| `round-trip-trusts-the-removal` | law-detection | killed | `aCharacterLostWhereOthersJoinIsReported` |
| `round-trip-trusts-the-insert` | law-detection | killed | `anInsertInTheWrongPlaceWhereOthersJoinIsReported` |
| `round-trip-compares-with-a-collection-made-by-insert` | law-detection | killed | `anInsertInTheWrongPlaceWhereOthersJoinIsReported` |
| `round-trip-excuses-what-did-not-join` | law-detection | killed | `aListThatRearrangesOrDropsItsElementsIsReported` |
| `round-trip-ignores-the-elements-before` | law-detection | killed | `aListThatRearrangesOrDropsItsElementsIsReported` |
| `round-trip-ignores-the-elements-after` | law-detection | killed | `aListThatRearrangesOrDropsItsElementsIsReported` |
| `iterator-law-gives-up-early` | law-detection | killed | `aSequenceThatEndsPasses` |
| `iterator-law-stops-one-early` | law-detection | killed | `theLimitIsTheLongestSequenceThatPasses` |
| `iterator-law-accepts-an-endless-sequence` | law-detection | killed | `detectsInfiniteIterator` |
| `iterator-law-ignores-the-underestimated-count` | law-detection | killed | `aHighUnderestimatedCountRaisesTheLimit` |
| `iterator-law-loses-the-limit` | law-detection | killed | `aCollectionCheckPassesTheLimitOn` |
| `termination-law-gives-up-early` | law-detection | killed | `aLongSequenceThatStartsAgainIsReported` |
| `termination-law-reads-every-endless-sequence` | law-detection | killed | `anEndlessSequenceIsReadToTheLimitOnlyByTheFirstTrial` |
| `termination-law-forgets-the-skip` | law-detection | killed | `anEndlessSequenceIsNotReadThatFarWhenTheLawIsSkipped` |
| `case-law-ignores-the-given-value` | law-detection | killed | `aCaseLeftOutIsReported` |
| `case-law-allows-a-case-twice` | law-detection | killed | `detectsDuplicatingCasesInAllCases` |
| `case-law-accepts-an-empty-list` | law-detection | killed | `anEmptyListIsReportedWithoutRunningTheGenerator` |
| `overflow-law-trusts-the-adding-flag` | law-detection | killed | `aMissingOverflowFlagIsReported` |
| `overflow-law-trusts-the-subtracting-flag` | law-detection | killed | `aMissingOverflowFlagIsReported` |
| `overflow-law-trusts-the-multiplying-flag` | law-detection | killed | `aMissingOverflowFlagIsReported` |
| `overflow-law-uses-the-generated-operand-only` | law-detection | killed | `theReportNamesTheMissingFlag` |
| `overflow-law-skips-the-product-of-the-bounds` | law-detection | killed | `anOverflowThatKeepsTheSignIsNotMissed` |
| `overflow-law-forgets-minus-one` | law-detection | killed | `theExpectedFlagsAreRight` |
| `overflow-law-forgets-the-two-bit-type` | law-detection | killed | `aTwoBitIntegerPasses` |
| `overflow-law-trusts-the-magnitude` | law-detection | killed | `aWrongMagnitudeIsNotBlamedOnTheFlags` |
| `product-orders-row-major` | enumeration-machinery | killed | `productWalkMatchesABruteForceSummedSizeOrdering` |
| `prefix-forgets-full-count` | enumeration-machinery | killed | `prefixTruncatesButRemembersTheFullSpace` |
| `walk-does-not-stop-at-first-failure` | enumeration-machinery | killed | `aWalkStopsAtTheFirstFailure` |
| `map-collapses-size-buckets` | enumeration-machinery | killed | `mapKeepsOrderSizesAndAddresses` |
| `formatter-offers-a-seed-for-a-walk` | enumeration-machinery | killed | `aCompleteWalkSaysSoAndOffersNoSeed` |
| `coverage-complete-off-by-one` | enumeration-machinery | killed | `coverageIsCompleteOnlyWhenEveryCaseWasSeen` |
| `vacuity-ignores-a-complete-walk` | enumeration-machinery | killed | `vacuityMessageDistinguishesItsTwoCauses` |
| `enumerated-ternary-degenerates-to-pairs` | enumeration-machinery | killed | `walkedSuiteReportsCoverage` |
| `enumerated-failure-drops-the-law-message` | enumeration-machinery | killed | `walkedCounterexampleCarriesBothHalves` |
| `walked-chain-drops-inherited-laws` | algebraic-walk | killed | `groupWalkChainsInherited` |
| `semilattice-chains-to-the-wrong-parent` | algebraic-walk | killed | `semilatticeWalkChainsWholeCluster` |
| `walked-ring-drops-right-distributivity` | algebraic-walk | killed | `ringWalkCoversEveryLaw` |
| `layout-space-never-prepends` | space-sampling | killed | `layoutSpaceReachesWrappedBuffers` |
| `layout-space-loses-its-size-ordering` | space-sampling | killed | `layoutSpaceIsSmallestFirst` |
| `bridge-draws-from-a-truncated-range` | space-sampling | killed | `theBridgeReachesMostOfASmallSpace` |
| `carrier-walk-does-not-stop-at-first-failure` | carrier-walk | killed | `carrierEnumerationFindsWhatOneCarrierCannot` |
| `carrier-run-ignores-the-per-carrier-budget` | carrier-walk | killed | `perCarrierBudgetIsWhatCounts` |
| `carrier-coverage-always-reports-complete` | carrier-walk | killed | `carrierEnumerationFindsWhatOneCarrierCannot` |
| `carrier-suite-error-swallowed` | carrier-walk | killed | `aThrowingSuiteFailsTheWalk` |
| `carrier-suite-error-names-the-first-carrier` | carrier-walk | killed | `theErrorNamesTheThrowingCarrier` |
| `carrier-walk-continues-past-a-throwing-suite` | carrier-walk | killed | `theWalkStopsAtTheThrowingCarrier` |
| `carrier-suite-error-wraps-control-flow` | carrier-walk | killed | `cancellationIsNotWrapped` |
| `thorough-is-not-ten-thousand` | budget-naming | killed | `everyBudgetIsATrialCountAndNothingElse` |
| `deprecated-exhaustive-loses-its-argument` | budget-naming | killed | `theDeprecatedExhaustiveSpellingStillResolvesToACount` |
| `comparable-antisymmetry-never-counts` | rare-antecedent | killed | `comparableConditionalLawsReportHowOftenTheyApplied` |
| `walked-comparable-drops-inherited-laws` | rare-antecedent | killed | `walkedComparableRunsTheSameLawsAsSampled` |
| `pool-compares-only-the-previous-draw` | equal-value-pooling | killed | `thePoolReportsDrawsAndPairs` |
| `chain-walk-skips-an-earlier-middle` | equal-value-pooling | killed | `aChainIsFoundWhicheverMemberIsDrawnLast` |
| `chain-walk-skips-the-newest-middle` | equal-value-pooling | killed | `aChainIsFoundWhicheverMemberIsDrawnLast` |
| `pooled-failure-is-not-shrunk` | equal-value-pooling | killed | `aPooledFailureShrinks` |
| `pooled-trials-count-pairs` | equal-value-pooling | killed | `thePoolReportsDrawsAndPairs` |
| `pooled-run-ignores-the-seed` | equal-value-pooling | killed | `theSeedReplaysThePool` |
| `every-binary-law-pools` | equal-value-pooling | killed | `onlyTheThreeLawsThatNeedEqualValuesPool` |
| `inherited-laws-drop-the-pairing` | equal-value-pooling | killed | `onlyTheThreeLawsThatNeedEqualValuesPool` |
| `default-pairing-pools` | equal-value-pooling | killed | `theDefaultDoesNotPool` |
| `formatter-counts-pooled-applications-against-trials` | equal-value-pooling | killed | `theFormatterSaysThePoolAndCountsAmongPairs` |
| `scheduler-wakes-sleepers-before-quiescence` | virtual-time | killed | `aSourceSlowToReachItsSleepIsWaitedFor` |
| `hook-diverts-nothing` | virtual-time | killed | `aSourceSlowToReachItsSleepIsWaitedFor` |
| `virtual-clock-wakes-the-latest-sleeper` | virtual-time | killed | `sleepersWakeInDeadlineOrderThenRegistrationOrder` |
| `virtual-clock-breaks-ties-by-latest-registration` | virtual-time | killed | `sleepersWakeInDeadlineOrderThenRegistrationOrder` |
| `cancelled-sleep-waits-out-its-deadline` | virtual-time | killed | `cancellationWakesASleeperWithoutMovingTime` |
| `horizon-is-ignored` | virtual-time | killed | `aRunThatWouldPassItsHorizonFailsInsteadOfAdvancing` |
| `hook-replaces-a-foreign-hook` | virtual-time | killed | `refusesAHookItDidNotInstall` |
| `hook-removed-while-runs-remain` | virtual-time | killed | `installsOnceAndRemovesWithTheLastRun` |
| `cancellation-law-ignores-promptness` | virtual-time | killed | `cancellationLawRejectsASleepThatIgnoresCancellation` |
| `run-leaves-sleepers-parked` | virtual-time | killed | `aSleeperTheBodyLeftBehindIsWokenWhenTheRunEnds` |
| `nested-run-is-not-refused` | virtual-time | killed | `aRunInsideARunIsRefused` |
| `collector-drops-allow-nan` | inherited-options | killed | `allowNaNPropagatesToInheritedFloatingPointSuite` |
| `binary-float-rebuild-drops-allow-nan` | inherited-options | killed | `allowNaNPropagatesToInheritedFloatingPointSuite` |
| `collector-swallows-non-violations` | inherited-options | killed | `inheritedCollectorRethrowsNonViolations` |
| `nonfatal-violation-records-as-error` | enforcement-reporting | killed | `subStrictViolationUnderDefaultIsAWarningNotAFailure` |
| `nonfatal-violation-is-silent` | enforcement-reporting | killed | `subStrictViolationUnderDefaultIsAWarningNotAFailure` |
| `default-enforcement-escalates-every-tier` | enforcement-reporting | killed | `unstableHasherDoesNotThrowByDefault` |
| `suppressed-violation-is-reported` | enforcement-reporting | killed | `suppressedAndExpectedViolationsStayQuiet` |
| `strict-violation-is-also-recorded` | enforcement-reporting | killed | `aStrictViolationIsThrownRatherThanMerelyRecorded` |
| `sendable-seeds-drop-error` | discovery-sendable | killed | `standardLibraryRefinementSuppliesSendable` |
| `sendable-seeds-drop-task-executor` | discovery-sendable | killed | `standardLibraryRefinementSuppliesSendable` |
| `sendable-seeds-ignore-shadowing` | discovery-sendable | killed | `moduleProtocolShadowsSeed` |
| `sendable-keeps-swift-qualifier` | discovery-sendable | killed | `qualifiedSpellings` |
| `sendable-keeps-concurrency-qualifier` | discovery-sendable | killed | `qualifiedSpellings` |
| `sendable-keeps-foundation-qualifier` | discovery-sendable | killed | `qualifiedSpellings` |
| `actor-is-not-sendable` | discovery-sendable | killed | `actorIsSendable` |
| `foundation-seeds-unused` | discovery-sendable | killed | `foundationRefinementSuppliesSendable` |
| `foundation-seeds-drop-localized-error` | discovery-sendable | killed | `foundationRefinementSuppliesSendable` |
| `foundation-nested-seed-unqualified` | discovery-sendable | killed | `foundationRefinementSuppliesSendable` |
| `namesakes-hide-nothing` | discovery-namesakes | killed | `namesakeLendsNoConformances` |
| `namesakes-hide-exact-name-only` | discovery-namesakes | killed | `nestedInNamesakeIsHidden` |
| `namesakes-alias-not-hidden` | discovery-namesakes | killed | `namesakeAliasIsHidden` |
| `namesakes-hide-the-targets-own` | discovery-namesakes | killed | `theTargetsTypeComesFirst` |
| `summary-ties-in-dictionary-order` | discovery-summary | killed | `tiesSortByName` |
| `usage-omits-a-flag` | discovery-usage | killed | `everyFlagIsDocumented` |
| `enum-cases-ignore-their-column` | expression-layout | killed | `payloadCaseKeepsItsMapUnderItsZip` |
| `nested-zip-bakes-column-twelve` | expression-layout | killed | `elevenMembersNestIntoAnOuterZipOfGroups` |
| `stub-splices-without-its-column` | expression-layout | killed | `anEnumsCasesSitUnderUsing` |
| `scaffold-body-not-placed` | expression-layout | killed | `aMultiLineBodySitsUnderTheFunction` |
| `recursive-arms-share-a-column` | expression-layout | killed | `continuationLinesAreReindented` |
| `drawing-default-loses-xoshiro-state` | backend-seam | killed | `sampleOnlyBackendReplaysTheHistoricalDraws` |
| `per-trial-driver-bypasses-the-backend` | backend-seam | killed | `drawingOnlyBackendDrivesPerTrialLawsWithItsOwnGenerator` |
| `sample-default-loses-xoshiro-state` | backend-seam | killed | `sampleCallOnAXoshiroEngineReplaysTheHistoricalDraws` |
| `replaced-generator-continues-unseeded` | backend-seam | killed | `sampleOnlyBackendContinuesFromAReplacedGenerator` |
| `validator-checks-against-a-fifo-fingerprint` | replay-fingerprint | killed | `fifoStoredIsRefusedUnderSeeded` |
| `relaxation-ignores-the-scheduling-strategy` | replay-fingerprint | killed | `seededStoredIsRefusedUnderFIFO` |
| `strategy-stamped-where-it-is-not-in-effect` | replay-fingerprint | killed | `aSyncLawUnderSeededKeepsItsFIFOFingerprintAndText` |
| `relaxation-ignores-the-threading-model` | replay-fingerprint | killed | `aModelIsRefusedUnderTheOther` |
| `threading-stamped-where-it-is-not-in-effect` | replay-fingerprint | killed | `singleThreadedNotInEffectRecordsNothing` |
| `single-threaded-is-never-stamped` | replay-fingerprint | killed | `modelsHaveStableIdentifiersAndDisplayNames` |
| `single-threaded-still-splits-at-hops` | virtual-time | killed | `onlySplittingLetsAnotherTaskInAtAHop` |
| `every-diverted-job-runs-next` | virtual-time | killed | `singleThreadedStillChoosesBetweenTasks` |
| `defaulted-variable-not-recorded` | derivation | killed | `initializedConstantsAreSkipped` |
| `radix-law-name-cut-short` | law-vocabulary | killed | `exportedVocabularyCoversLawNamesWithADigit` |
| `value-does-not-end-the-shared-type` | derivation | killed | `valueEndsTheSharedType` |
| `sampled-failure-reported-as-a-walk` | space-sampling | killed | `aSampledFailurePrintsTheSeedThatReplaysIt` |
| `carrier-failure-keeps-the-first-seed` | carrier-walk | killed | `aCarrierWalkPrintsTheFailingCarriersSeed` |
| `carrier-failure-keeps-the-first-tier` | carrier-walk | killed | `aLaterFailureIsReportedWhole` |
| `carrier-expected-violation-lost` | carrier-walk | killed | `anExpectedViolationIsKept` |
| `carrier-warning-hides-a-strict-failure` | carrier-walk | killed | `theStrictestFailureWins` |
| `carrier-applications-not-added-up` | carrier-walk | killed | `applicationsAddUp` |
| `carrier-walk-stops-at-a-warning` | carrier-walk | killed | `aWarningDoesNotHideALaterFailure` |
| `carrier-walk-ignores-strict-enforcement` | carrier-walk | killed | `strictEnforcementStopsAtAnyFailure` |
| `carrier-warning-loses-its-position` | carrier-walk | killed | `aWalkThatOnlyWarnsGoesOn` |
| `inherited-check-reports-too` | inherited-options | killed | `aStrictCheckNamesInheritedFailures` |
| `carrier-walk-repeats-a-warning` | carrier-walk | killed | `aWalkWarnsOncePerCarrier` |
| `carrier-warning-does-not-name-the-carrier` | carrier-walk | killed | `aWalkWarnsOncePerCarrier` |
| `nested-carrier-warning-names-one-carrier` | carrier-walk | killed | `aNestedWalkWarnsOnce` |
| `carrier-suite-loses-strict-enforcement` | carrier-walk | killed | `aDroppedFailureThatThrows` |
| `carrier-walk-merges-before-it-warns` | carrier-walk | killed | `anUnreportedFailureIsNotLost` |
| `zero-seed-is-used-as-given` | backend-seam | killed | `aPerTrialLawVariesItsInputs` |
| `sequences-forget-the-full-count` | enumeration-machinery | killed | `sequencesRememberTheFullSpace` |
| `emptied-product-claims-the-whole-space` | enumeration-machinery | killed | `anEmptiedFactorIsNotTheWholeSpace` |
| `unrun-law-reported-as-if-it-ran` | enforcement-reporting | killed | `aRefusedBudget` |
| `unrun-law-judged-by-its-trials` | enforcement-reporting | killed | `refusedOnOneCarrier` |
| `minimal-keyed-nested-writes-lost` | minimal-codec | killed | `enumCaseValues` |
| `minimal-unkeyed-nested-writes-lost` | minimal-codec | killed | `everyNesting` |
| `minimal-superclass-writes-lost` | minimal-codec | killed | `superclass` |
| `minimal-second-container-starts-over` | minimal-codec | killed | `superclass` |
| `minimal-second-array-starts-over` | minimal-codec | killed | `nestedTwice` |
| `minimal-encoded-value-cannot-be-added-to` | minimal-codec | killed | `addingToAnEncodedValue` |
| `minimal-super-decoder-reads-the-subclass` | minimal-codec | killed | `superclass` |
| `minimal-first-write-for-a-key-wins` | minimal-codec | killed | `keyWrittenTwice` |
| `minimal-nothing-written-is-null` | minimal-codec | killed | `writingNothing` |
| `minimal-codec-refuses-infinity` | minimal-codec | killed | `numbersOutsideJSON` |
| `minimal-codec-bytes-nest` | minimal-codec | killed | `bytesDoNotNest` |
| `minimal-codec-reverses-arrays` | minimal-codec | killed | `containersKeepTheirContents` |
| `minimal-codec-accepts-damaged-bytes` | minimal-codec | killed | `damagedBytes` |
| `minimal-codec-accepts-a-wrong-count` | minimal-codec | killed | `damagedBytes` |
| `minimal-array-copied-for-each-item` | minimal-codec | killed | `arrayGrowsInPlace` |
| `minimal-dictionary-copied-for-each-entry` | minimal-codec | killed | `dictionaryGrowsInPlace` |
| `minimal-codec-accepts-a-value-that-writes-nothing` | minimal-codec | killed | `codableCheckFails` |
| `minimal-single-value-that-writes-nothing-is-refused` | minimal-codec | killed | `allowedInside` |
| `minimal-single-value-replaces-a-container` | minimal-codec | killed | `afterAContainer` |
| `minimal-second-single-value-replaces-the-first` | minimal-codec | killed | `afterASingleValue` |
| `minimal-single-value-refused-after-an-error` | minimal-codec | killed | `afterAnError` |
| `minimal-container-after-a-number-writes-nowhere` | minimal-codec | killed | `containerAfterASingleValue` |
| `minimal-super-encoder-conflict-goes-unseen` | minimal-codec | killed | `insideAnother` |
| `minimal-refusal-hidden-by-a-later-error` | minimal-codec | killed | `anErrorOfItsOwnLater` |
| `minimal-refusal-blames-a-later-value` | minimal-codec | killed | `valueEncodedLater` |
| `minimal-single-value-that-throws-counts-as-nothing` | minimal-codec | killed | `keptAfterAnError` |
| `violation-lists-only-the-failures` | enforcement-reporting | killed | `everyLawIsThere` |
| `carrier-violation-claims-the-passes` | carrier-walk | killed | `aWalkThatStoppedAtTheEnd` |
| `carrier-walk-drops-passes-beside-a-failure` | carrier-walk | killed | `aWalkThatGoesOn` |
| `carrier-refusal-hides-a-refutation` | carrier-walk | killed | `aRefusalBeforeAFailure` |
| `violation-trusts-an-incomplete-list` | enforcement-reporting | killed | `anIncompleteList` |
| `integers-in-a-type-that-adds-are-full` | derived-integer-range | killed | `EndToEndMonoidPropertyLawTests` |
| `integers-bounded-in-every-type` | derived-integer-range | killed | `everyInteger` |
| `semilattice-counts-as-adding` | derived-integer-range | killed | `combinations` |
| `floating-point-counts-as-adding` | derived-integer-range | killed | `combinations` |
| `strideable-does-not-count-as-adding` | derived-integer-range | killed | `EndToEndDayPropertyLawTests` |
| `parts-of-a-type-that-adds-are-full` | derived-integer-range | killed | `partsOfTheRoot` |
| `type-that-adds-is-full-inside-another` | derived-integer-range | killed | `partsOfANestedTypeThatAdds` |
| `generator-kept-by-name-alone` | derived-integer-range | killed | `nestedInATypeThatAdds` |
| `parts-of-an-alias-are-full` | derived-integer-range | killed | `aliasForAStruct` |
| `recursive-helpers-share-a-name` | derived-integer-range | killed | `recursion` |
| `collection-initializer-draws-every-integer` | derived-integer-range | killed | `initializers` |
| `enum-payload-draws-every-integer` | derived-integer-range | killed | `enumPayload` |
| `macro-does-not-bound-integers` | derived-integer-range | killed | `semigroupConformanceEmitsPeerSuite` |
| `discovery-does-not-bound-parts` | derived-integer-range | killed | `integersInATypeThatAdds` |
| `scaffold-does-not-bound-integers` | derived-integer-range | killed | `boundsTheIntegersOfATypeThatAdds` |
| `parts-of-a-scanned-type-that-adds-are-full` | derived-integer-range | killed | `thePartsOfATypeThatAddsAreSmall` |
| `distribution-counts-draws` | hash-distribution | killed | `fewValues` |
| `distribution-counts-nan-as-values` | hash-distribution | killed | `notEqualToThemselves` |
| `distribution-never-reports` | hash-distribution | killed | `constantHash` |
| `distribution-compares-every-pair` | hash-distribution | killed | `fewComparisons` |
| `copy-laws-copy-only-a-fresh-value` | copy-laws | killed | `storageMadeByTheFirstChangeIsCaughtByBothValueLaws` |
| `copy-laws-copy-only-a-changed-value` | copy-laws | killed | `aLeakThatTheFirstChangeEndsIsStillCaught` |
| `copy-laws-blame-a-change-that-cannot-be-repeated` | copy-laws | killed | `aChangeThatMakesANewIDIsNotALeak` |
| `copy-laws-change-a-value-too-often` | copy-laws | killed | `noValueGetsMoreChangesThanTheLongestSequence` |
| `interleaving-law-changes-a-value-too-often` | copy-laws | killed | `noValueGetsMoreChangesThanTheLongestSequence` |
| `copy-laws-keep-needless-first-changes` | copy-laws | killed | `storageMadeByTheFirstChangeIsCaughtInACopyMethod` |
| `copy-laws-draw-the-same-changes-twice` | copy-laws | killed | `theChangeBeforeTheCopyMayDifferFromTheOneAfterIt` |
| `copy-law-reports-a-run-that-passed` | copy-laws | killed | `theUnshrunkReportDescribesTheRunThatFailed` |
| `defensive-copy-blames-sharing-for-an-emptied-source` | copy-laws | killed | `aCopyMethodThatEmptiesItsSourceIsCaught` |
| `copy-laws-never-change-the-original-after-the-copy` | copy-laws | killed | `aLeakIntoAChangedOriginalNeedsAChangeToItAfterTheCopy` |
| `copy-laws-always-copy-after-one-change` | copy-laws | killed | `storageMadeByTheSecondChangeIsCaught` |
| `copy-laws-skip-fresh-probes-that-differ` | copy-laws | killed | `probesThatAreNeverEqualAreReported` |
| `copy-law-reproduction-leaves-out-the-first-changes` | copy-laws | killed | `storageMadeByTheFirstChangeIsCaughtByBothValueLaws` |
| `copy-equality-always-holds` | copy-laws | killed | `anEmptyCopyIsReported` |
| `copy-equality-checks-only-a-fresh-object` | copy-laws | killed | `aCopyThatLosesOnePropertyIsReported` |
| `copy-equality-checks-only-a-changed-object` | copy-laws | killed | `aCopyThatLosesWhatAFreshObjectHoldsIsReported` |
| `copy-equality-blames-a-faithful-copy-of-a-nan` | copy-laws | killed | `aCopiedListOfNaNIsNotReported` |
| `copy-equality-lets-off-any-source-with-a-nan` | copy-laws | killed | `anEmptyCopyOfAListOfNaNIsReported` |
| `copy-equality-lets-off-copies-that-differ` | copy-laws | killed | `aCopyWithANewIDIsReported` |
| `copy-equality-blames-a-copy-for-its-emptied-source` | copy-laws | killed | `aCopyMethodThatEmptiesItsSourceIsReportedAsThat` |
| `copy-equality-reports-a-run-that-passed` | copy-laws | killed | `theUnshrunkReportDescribesTheRunThatFailed` |
| `single-copy-law-blames-sharing-for-unequal-probes` | copy-laws | killed | `bothMessagesOfEachLawSayThatTheProbesDiffer` |
| `interleaving-law-blames-sharing-for-unequal-probes` | copy-laws | killed | `bothMessagesOfEachLawSayThatTheProbesDiffer` |
| `defensive-copy-blames-sharing-for-unequal-probes` | copy-laws | killed | `bothMessagesOfEachLawSayThatTheProbesDiffer` |
| `single-copy-law-blames-sharing-for-no-repeat` | copy-laws | killed | `aFailureThatDoesNotRepeatIsNotCalledALeak` |
| `interleaving-law-blames-sharing-for-no-repeat` | copy-laws | killed | `aFailureThatDoesNotRepeatIsNotCalledALeak` |
| `defensive-copy-blames-sharing-for-no-repeat` | copy-laws | killed | `aFailureThatDoesNotRepeatIsNotCalledALeak` |
| `interleaving-law-blames-sharing-for-no-changes` | copy-laws | killed | `aRunWithNoChangesIsNotCalledALeak` |
| `defensive-copy-blames-sharing-for-no-changes` | copy-laws | killed | `aRunWithNoChangesIsNotCalledALeak` |
| `defensive-copy-clears-an-unsteady-copy-method` | copy-laws | killed | `aCopyMethodAtFaultIsNotBlamedOnTheProbes` |
| `defensive-copy-blames-the-copy-method-for-unequal-probes` | copy-laws | killed | `unequalProbesAreNotBlamedOnTheCopyMethod` |
| `copy-laws-compare-one-pair-of-probes` | copy-laws | killed | `moreThanOnePairOfProbesIsCompared` |
| `defensive-copy-hides-the-copy-method-behind-a-probe` | copy-laws | killed | `aCopyMethodAtFaultIsNotHiddenByAnUnequalProbe` |
| `defensive-copy-tries-the-copy-method-once` | copy-laws | killed | `aCopyMethodIsTriedMoreThanOnce` |
| `interleaving-law-trusts-every-change` | copy-laws | killed | `aChangeThatMakesANewIDIsNotALeak` |
| `interleaving-law-makes-one-replay-at-a-time` | copy-laws | killed | `aChangeThatStoresTheOrderOfASetIsNotALeak` |
| `interleaving-law-changes-the-replays-one-by-one` | copy-laws | killed | `aChangeThatTakesTheNextOfAFewValuesIsNotALeak` |
| `interleaving-law-copies-the-replays` | copy-laws | killed | `aLeakThatOnlyACopiedValueShowsIsCaught` |
| `interleaving-law-replays-without-the-first-changes` | copy-laws | killed | `aChangeThatOnlySomeStatesMakeUnrepeatableIsNotALeak` |
| `interleaving-law-blames-the-changes-for-an-unequal-probe` | copy-laws | killed | `unequalProbesAreNotBlamedOnTheChanges` |
| `interleaving-law-replays-on-unequal-probes` | copy-laws | killed | `unequalProbesAreNotBlamedOnTheChanges` |
| `interleaving-law-tries-each-change-alone` | copy-laws | killed | `onlyTheChangesThatCannotBeRepeatedAreLeftOut` |
| `interleaving-law-stops-at-a-change-it-leaves-out` | copy-laws | killed | `onlyTheChangesThatCannotBeRepeatedAreLeftOut` |
| `interleaving-law-forgets-the-first-changes` | copy-laws | killed | `onlyTheChangesThatCannotBeRepeatedAreLeftOut` |
| `interleaving-law-tries-a-change-twice` | copy-laws | killed | `aLeakBesideARandomChangeIsCaughtInOneTrial` |
| `interleaving-law-stops-at-128-replays` | copy-laws | killed | `aRandomChangeIsNotALeak` |
| `interleaving-law-drops-a-leak-that-does-not-repeat` | copy-laws | killed | `aLeakThatShowsOnlyNowAndThenIsCaught` |
| `interleaving-law-gives-up-on-a-change-it-cannot-repeat` | copy-laws | killed | `aLeakBesideAChangeThatMakesANewIDIsCaught` |
| `interleaving-law-trusts-what-is-left` | copy-laws | killed | `aRandomChangeIsNotALeak` |
| `interleaving-law-names-the-changes-it-left-out` | copy-laws | killed | `aLeakBesideAChangeThatMakesANewIDIsCaught` |
| `interleaving-law-asks-twice-for-the-leak` | copy-laws | killed | `aFailureThatDoesNotRepeatIsNotCalledALeak` |
| `generated-file-forgets-its-helpers` | recursive-helpers | killed | `theHelperIsWrittenAboveTheSuites` |
| `scaffold-forgets-its-helpers` | recursive-helpers | killed | `scaffoldsCarryTheirHelpers` |
| `scan-reads-the-helpers-too-early` | recursive-helpers | killed | `theHelperIsWrittenAboveTheSuites` |
| `helpers-of-helpers-are-forgotten` | recursive-helpers | killed | `helpersOfHelpersAreWritten` |
| `every-helper-is-written` | recursive-helpers | killed | `helpersNothingCallsAreLeftOut` |
| `helpers-are-not-private` | recursive-helpers | killed | `scaffoldsCarryTheirHelpers` |
| `recursive-lists-keep-eight` | recursive-helpers | killed | `theLiveCopyIsWhatIsWritten` |
| `every-list-in-a-helper-is-short` | recursive-helpers | killed | `onlyRecursiveListsAreShort` |
| `only-the-innermost-list-is-short` | recursive-helpers | killed | `onlyRecursiveListsAreShort` |
| `list-search-ignores-commas` | recursive-helpers | killed | `onlyRecursiveListsAreShort` |
| `lists-in-the-last-level-keep-eight` | recursive-helpers | killed | `listsOfAnotherSuchTypeAreShort` |
| `bounded-recursive-lists-keep-eight` | recursive-helpers | killed | `recursion` |
| `helper-name-keeps-backticks` | recursive-helpers | killed | `escapedNames` |
| `alias-answer-is-kept` | recursive-helpers | killed | `anAliasIsNotWhereATypeRepeats` |
| `untested-type-leaves-its-function` | recursive-helpers | killed | `aTypeWithoutATestLeavesNoFunction` |
| `two-functions-of-one-name` | recursive-helpers | killed | `twoFunctionsOfOneNameAreNotBothWritten` |
| `async-report-loses-the-step` | interaction-report | killed | `theFailingStepIsNamedAsForAnyOtherReducer` |
| `async-report-lists-every-action` | interaction-report | killed | `theStepComesFromTheRunThatFailed` |
| `async-report-loses-the-initial-state` | interaction-report | killed | `theInitialStateIsNamedWhenItBreaksTheRule` |
| `async-report-loses-the-action` | interaction-report | killed | `theActionThatIsNotIdempotentIsNamedAsForAnyOtherReducer` |
| `async-report-counts-from-zero` | interaction-report | killed | `theStepComesFromTheRunThatFailed` |
| `vacuous-pass-ignores-its-suppression` | enforcement-reporting | killed | `nothingIsThrownUnderStrictEnforcement` |
| `carrier-vacuous-pass-hides-a-refutation` | carrier-walk | killed | `aRealCounterexampleOnALaterCarrierIsReported` |
| `carrier-vacuity-judged-by-the-total` | carrier-walk | killed | `aRealCounterexampleOnALaterCarrierIsReported` |
| `vacuity-mark-leaves-the-check` | enforcement-reporting | killed | `theResultEqualsOneMadeOfItsPublicParts` |
| `applications-count-the-shrinking` | rare-antecedent | killed | `discriminationAppliesOnceWhenItsFirstCaseFails` |
| `applications-miss-the-failing-trial` | rare-antecedent | killed | `discriminationAppliesOnceWhenItsFirstCaseFails` |
| `half-built-answer-is-kept` | recursive-groups | killed | `aPairGetsTwoFunctions` |
| `failed-type-leaves-its-callers` | recursive-groups | killed | `aFailureReachesWhatWasWorkedOutBefore` |
| `group-closes-too-early` | recursive-groups | killed | `answersStandByThemselves` |
| `asked-types-count-as-used` | recursive-groups | killed | `whatIsNotUsedDoesNotCount` |
| `endless-types-get-functions` | recursive-groups | killed | `anEndlessPairIsRefused` |
| `holders-of-endless-types-are-endless` | recursive-groups | killed | `anEndlessPairIsRefused` |
| `endless-group-is-not-tried-again` | recursive-groups | killed | `anotherInitializerIsTried` |
| `bare-call-spends-the-budget` | recursive-groups | killed | `aBareCallSpendsNothing` |
| `empty-list-of-the-wrong-type` | recursive-groups | killed | `aPairGetsTwoFunctions` |
| `group-forgets-its-imports` | recursive-groups | killed | `importsAreShared` |
| `turned-down-initializer-keeps-its-types` | recursive-groups | killed | `whatATurnedDownInitializerAskedForIsForgotten` |
| `function-name-stops-at-an-emoji` | recursive-groups | killed | `anyNameThatSwiftTakes` |
| `endless-types-have-no-way-out` | recursive-groups | killed | `aCircleIsBrokenWhereItCanBe` |
| `way-out-stays-in-the-circle` | recursive-groups | killed | `aWayOutLeadsOut` |
| `group-names-ignore-the-range` | recursive-groups | killed | `aTypeThatAddsEndsToo` |
| `group-keeps-the-last-imports` | recursive-groups | killed | `importsAreShared` |
| `skipped-initializer-stays-skipped` | recursive-groups | killed | `aSkippedInitializerIsTakenUpAgain` |
| `unsure-ways-out-go-along` | recursive-groups | killed | `aSureWayOutGoesFirst` |
| `law-test-macros-blame-the-suite-macro` | macro-errors | killed | `theErrorNamesTheMacroThatWasAttached` |
| `interaction-macro-blames-the-suite-macro` | macro-errors | killed | `theErrorNamesTheMacroThatWasAttached` |
| `tool-error-prints-as-code` | command-errors | killed | `aFileThatCannotBeWrittenIsAnErrorForAReader` |
| `tool-error-ends-with-success` | command-errors | killed | `aWrongLevelIsAnErrorOnOneLine` |
| `plugin-drops-the-tools-error` | command-errors | killed | `theToolsErrorBecomesThePlugins` |
| `plugin-calls-a-crash-a-status` | command-errors | killed | `aCrashIsNotAStatus` |
| `plugin-calls-a-flag-without-its-value-missing` | command-errors | killed | `aValueFlagAsTheLastArgumentThrows` |
| `tool-calls-a-missing-flag-a-missing-value` | command-errors | killed | `missingTargetThrows` |
| `plugin-takes-a-flag-for-a-value` | command-errors | killed | `aValueFlagBeforeAnotherFlagThrows` |
| `tool-takes-a-flag-for-a-value` | command-errors | killed | `aValueFlagBeforeAnotherFlagThrows` |
| `generated-file-imports-the-target-name` | module-name | killed | `importsTheModuleNotTheTarget` |
| `tool-loses-the-module-name` | module-name | killed | `theModuleIsImportedByItsOwnName` |
| `plugin-passes-the-target-as-the-module` | module-name | killed | `toolArgumentsPutThePathListsLast` |
| `codable-does-not-need-equatable` | needs-equatable | killed | `aTypeThatIsNotEquatableGetsNoCheckThatComparesIt` |
| `any-module-may-have-the-standard-name` | needs-equatable | killed | `aTypeThatMayBeEquatableIsNotWarnedAbout` |
| `payload-enum-counts-as-equatable` | needs-equatable | killed | `anEnumWithoutAssociatedValuesIsEquatableByItself` |
| `caseless-enum-counts-as-equatable` | needs-equatable | killed | `anEnumWithoutAssociatedValuesIsEquatableByItself` |
| `distributed-actor-is-not-equatable` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `attached-macros-are-ignored` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `every-attribute-hides-something` | needs-equatable | killed | `whatSaysNothingAboutEquatableIsNoReasonToKeepIt` |
| `attributes-in-conditions-are-ignored` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `enum-cases-in-conditions-are-ignored` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `nested-conditions-are-ignored` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `backticks-make-another-name` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `where-self-is-not-read` | needs-equatable | killed | `aProtocolOfYourOwnSuppliesIt` |
| `conditional-declarations-hide-others` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `private-declarations-hide-others` | needs-equatable | killed | `aPrivateProtocolDecidesNothingInOtherFiles` |
| `types-in-functions-are-read` | needs-equatable | killed | `whatSaysNothingAboutEquatableIsNoReasonToKeepIt` |
| `names-after-an-actor-are-wrong` | needs-equatable | killed | `whatSaysNothingAboutEquatableIsNoReasonToKeepIt` |
| `public-extensions-are-ignored` | needs-equatable | killed | `aPublicExtensionMakesWhatIsInItPublic` |
| `macros-on-the-type-around-are-ignored` | needs-equatable | killed | `aMacroOnTheTypeAroundItKeepsTheCheck` |
| `last-typealias-wins` | needs-equatable | killed | `anExtensionMayNameTheTypeInAnotherWay` |
| `unknown-names-count-as-harmless` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `any-namesake-will-do` | needs-equatable | killed | `aFrameworksClassIsNotTakenForADependencys` |
| `chains-end-after-one-step` | needs-equatable | killed | `aProtocolOfYourOwnSuppliesIt` |
| `superclass-extensions-are-ignored` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `standard-names-ignore-shadowing` | needs-equatable | killed | `aProtocolNamedLikeAStandardOneIsJudgedByItsOwnClause` |
| `qualified-names-are-shadowed` | needs-equatable | killed | `aTypeThatMayBeEquatableKeepsItsCheck` |
| `nested-names-are-shadowed` | needs-equatable | killed | `aNameInsideAnotherTypeMayMeanOneOfItsOwn` |
| `nested-declarations-are-taken-for-top-level-ones` | needs-equatable | killed | `whatSaysNothingAboutEquatableIsNoReasonToKeepIt` |
| `internal-namesakes-count` | needs-equatable | killed | `aDependencysInternalNamesakeDoesNotHideAStandardProtocol` |
| `dependencies-see-the-target` | needs-equatable | killed | `aDependencyDoesNotSeeWhatTheTargetDeclares` |
| `names-mean-the-same-everywhere` | needs-equatable | killed | `aDependencysDeclarationsAreNotMixedUpWithTheTargets` |
| `dependency-extends-the-targets-type` | needs-equatable | killed | `aDependencyCannotMakeTheTargetsTypeEquatable` |
| `names-are-taken-literally` | needs-equatable | killed | `anExtensionMayNameTheTypeInAnotherWay` |
| `typealiases-count-as-types` | needs-equatable | killed | `anExtensionMayNameTheTypeInAnotherWay` |
| `every-namesake-is-the-same` | needs-equatable | killed | `whatSaysNothingAboutEquatableIsNoReasonToKeepIt` |
| `extended-types-count-as-not-equatable` | needs-equatable | killed | `aTypeDeclaredElsewhereKeepsItsCheck` |
| `typealiases-are-judged-by-their-name` | needs-equatable | killed | `anExtensionMayNameTheTypeInAnotherWay` |
| `imports-are-ignored` | needs-equatable | killed | `aFrameworksClassIsNotTakenForADependencys` |
| `conditional-types-make-a-name-clear` | needs-equatable | killed | `anExtensionMayNameTheTypeInAnotherWay` |
| `names-are-looked-up-once-in-a-file` | needs-equatable | killed | `aNameIsLookedUpAgainInsideAnotherType` |
| `private-typealiases-hide-others` | needs-equatable | killed | `aPrivateProtocolDecidesNothingInOtherFiles` |
| `types-in-private-ones-count-as-unread` | needs-equatable | killed | `aTypeInsideAPrivateOneIsRead` |
| `conditional-imports-count-as-certain` | needs-equatable | killed | `aFrameworksClassIsNotTakenForADependencys` |
| `single-imports-count-as-whole-modules` | needs-equatable | killed | `aFrameworksClassIsNotTakenForADependencys` |
| `single-imports-are-ignored` | needs-equatable | killed | `aFrameworksClassIsNotTakenForADependencys` |
| `restricted-declarations-decide` | needs-equatable | killed | `aClassForSomeModulesOnlyIsNotTakenForAFrameworks` |
| `private-protocols-never-decide` | needs-equatable | killed | `aPrivateProtocolDecidesInItsOwnFile` |
| `check-left-out-without-a-comment` | needs-equatable | killed | `aTypeKeepsItsOtherChecks` |
| `check-left-out-of-the-summary` | needs-equatable | killed | `aTypeKeepsItsOtherChecks` |
| `advice-suggests-a-check-left-out` | needs-equatable | killed | `adviceDoesNotSuggestWhatTheTypeDeclares` |
| `advice-suggests-what-a-skipped-type-has` | needs-equatable | killed | `adviceDoesNotSuggestWhatTheTypeDeclares` |
| `macro-warns-whatever-the-clause-names` | needs-equatable | killed | `aTypeThatMayBeEquatableIsNotWarnedAbout` |
| `macro-does-not-warn-about-equatable` | needs-equatable | killed | `aCodableTypeThatIsNotEquatableIsWarnedAbout` |
| `macro-names-every-check` | needs-equatable | killed | `onlyTheChecksThatNeedItAreNamed` |
| `untyped-property-is-passed-over` | untyped-properties | killed | `literals` |
| `property-of-unknown-type-is-passed-over` | untyped-properties | killed | `unknown` |
| `attribute-does-not-hide-the-type` | untyped-properties | killed | `attribute` |
| `swifts-own-attributes-hide-the-type` | untyped-properties | killed | `ownAttribute` |
| `untyped-private-property-counts-as-internal` | untyped-properties | killed | `access` |
| `private-wrapped-property-is-recorded` | untyped-properties | killed | `privateWrapped` |
| `private-lazy-property-is-passed-over` | untyped-properties | killed | `lazyProperties` |
| `tuple-pattern-keeps-only-the-known-names` | untyped-properties | killed | `tuplePattern` |
| `bare-set-counts-as-a-type` | untyped-properties | killed | `unknown` |
| `any-call-names-a-type` | untyped-properties | killed | `unknown` |
| `private-empty-initializer-counts-as-usable` | untyped-properties | killed | `privateEmptyInitializer` |
| `summary-names-the-first-property` | untyped-properties | killed | `aPropertyWithoutAWrittenTypeIsNamed` |
| `wrapper-does-not-choose-the-type` | untyped-properties | killed | `theWrapperChoosesTheType` |
| `generic-wrapper-chooses-the-type` | untyped-properties | killed | `aGenericWrapperLeavesTheTypeToTheValue` |
| `any-member-is-a-case` | untyped-properties | killed | `anythingElseIsNotGuessed` |
| `case-with-a-value-is-a-case` | untyped-properties | killed | `anythingElseIsNotGuessed` |
| `call-of-a-generic-type-is-its-type` | untyped-properties | killed | `aCallOfAGenericTypeDoesNotSayWhatItHolds` |
| `cast-is-passed-over` | untyped-properties | killed | `arithmeticAndCasts` |
| `conditional-cast-counts` | untyped-properties | killed | `unknown` |
| `comparison-is-arithmetic` | untyped-properties | killed | `unknown` |
| `sum-of-strings-is-arithmetic` | untyped-properties | killed | `unknown` |
| `fraction-under-a-wrapper-is-a-double` | untyped-properties | killed | `attribute` |
| `wrappers-type-is-read-in-the-struct` | untyped-properties | killed | `theWrappersTypeIsReadInTheWrapper` |
| `wrappers-type-is-not-compared` | untyped-properties | killed | `theWrappersTypeIsReadInTheWrapper` |
| `outermost-wrapper-chooses-the-type` | untyped-properties | killed | `theInnermostWrapperChoosesTheType` |
| `wrappers-argument-is-passed-over` | untyped-properties | killed | `aGenericWrapperLeavesTheTypeToTheValue` |
| `unread-wrapper-is-guessed` | untyped-properties | killed | `aWrapperWhoseTypeIsNotWrittenIsReadFromItsValue` |
| `wrapped-list-is-the-values-type` | untyped-properties | killed | `aListOfTheParameterIsNotTheValuesType` |
| `wrappers-own-value-is-not-read` | untyped-properties | killed | `aWrapperWhoseTypeIsNotWrittenIsReadFromItsValue` |
| `capital-case-is-no-case` | untyped-properties | killed | `otherSpellingsOfACaseShowItToo` |
| `alias-of-an-enum-is-not-followed` | untyped-properties | killed | `otherSpellingsOfACaseShowItToo` |
| `self-in-a-name-is-not-read` | untyped-properties | killed | `aTypeInsideSelfIsFound` |
| `generic-type-gets-a-check` | generic-types | killed | `oneWithAnOpenParameterIsSkipped` |
| `nested-in-generic-gets-a-check` | generic-types | killed | `oneWithAnOpenParameterIsSkipped` |
| `any-same-type-closes-the-type` | generic-types | killed | `oneWithAnOpenParameterIsSkipped` |
| `parameters-may-fix-each-other` | generic-types | killed | `oneWithAnOpenParameterIsSkipped` |
| `closed-extension-counts-as-open` | generic-types | killed | `oneThatCanBeNamedIsKept` |
| `type-arguments-are-ignored` | generic-types | killed | `oneThatCanBeNamedIsKept` |
| `one-generic-declaration-decides` | generic-types | killed | `oneThatCanBeNamedIsKept` |
| `dependency-decides-for-the-target` | generic-types | killed | `aDependencysTypeMayBeTheGenericOne` |
| `concrete-gen-is-ignored` | generic-types | killed | `aGeneratorThatFixesTheParameterKeepsTheCheck` |
| `any-gen-fixes-the-parameters` | generic-types | killed | `aGeneratorThatLeavesTheParameterOpenDoesNot` |
| `generic-reason-comes-last` | generic-types | killed | `itIsTheReasonGivenBeforeTheOthers` |
| `macros-ignore-the-parameters` | generic-types | killed | `everyMacroWarnsAndWritesNothing` |
| `macros-ignore-what-is-around` | generic-types | killed | `aTypeInsideAnOpenOneGetsNothing` |
| `macro-gen-closes-the-type-around` | generic-types | killed | `everyTypeAroundItCounts` |
| `sibling-macros-do-not-check` | generic-types | killed | `everyMacroWarnsAndWritesNothing` |
| `bare-generic-name-is-used` | generic-types | killed | `aBareNameOfAGenericTypeIsNotUsed` |
| `bare-task-is-the-standard-one` | generic-types | killed | `extensions` |
| `any-module-has-an-array` | generic-types | killed | `extensions` |
| `non-sendable-class-gets-a-check` | class-sendable | killed | `oneThatNothingMakesSendableIsSkipped` |
| `main-actor-class-is-skipped` | class-sendable | killed | `oneThatMayBeSendableIsKept` |
| `class-with-gen-is-skipped` | class-sendable | killed | `oneThatMayBeSendableIsKept` |
| `unknown-protocol-lacks-sendable` | class-sendable | killed | `oneThatMayBeSendableIsKept` |
| `refining-names-stay-in-the-list` | class-sendable | killed | `noNameIsInBothLists` |
| `class-without-checks-is-skipped` | class-sendable | killed | `oneThatDeclaresNothingToCheckIsNotSkipped` |
| `advice-forgets-skipped-types` | class-sendable | killed | `noAdviceToDeclareWhatASkippedTypeDeclares` |
| `named-import-does-not-come-first` | dependency-types | killed | `anImportOfOneNameComesFirst` |
| `package-type-is-as-good-as-a-public-one` | dependency-types | killed | `aPublicTypeComesBeforeOneThatIsNot` |
| `passed-on-type-is-as-good-as-the-modules-own` | dependency-types | killed | `aModulesOwnTypeHidesTheOneItPassesOn` |
| `unimported-module-counts` | dependency-types | killed | `aNameOfAModuleThatTheFileDoesNotImportMeansNothing` |
| `modules-passed-on-are-not-seen` | dependency-types | killed | `aModuleThatIsPassedOnCounts` |
| `name-with-its-module-is-not-read` | dependency-types | killed | `aNameWithItsModuleIsThatModules` |
| `private-type-hides-a-dependencys` | dependency-types | killed | `aPrivateTypeOfTheTargetIsNotWhatAnotherFileMeans` |
| `dependencys-name-can-mean-the-targets-type` | dependency-types | killed | `aNameInADependencyNeverMeansTheTargetsType` |
| `two-types-of-one-name-are-both-used` | dependency-types | killed | `twoTypesOfOneNameAreNotBothUsed` |
| `internal-initializer-is-called` | dependency-types | killed | `whatTheTestCannotCallIsNotCalled` |
| `internal-gen-is-called` | dependency-types | killed | `onlyAPublicGenIsCalled` |
| `initializer-on-the-main-actor-is-called` | dependency-types | killed | `aTypeOnTheMainActorIsMadeOnlyByANonisolatedInitializer` |
| `unavailable-on-macos-is-called` | dependency-types | killed | `anInitializerThatATestCannotCallIsNotCalled` |
| `unavailable-on-tvos-is-not-called` | dependency-types | killed | `anInitializerMissingOnAnotherSystemIsCalled` |
| `spi-case-is-drawn` | dependency-types | killed | `anEnumIsMadeOfItsPublicCases` |
| `nested-type-is-as-public-as-it-says` | dependency-types | killed | `aTypeIsNoMorePublicThanTheOneAroundIt` |
| `whole-module-is-imported` | dependency-types | killed | `aPublicInitializerIsUsedAndTheModuleImported` |
| `actor-is-imported-as-an-actor` | dependency-types | killed | `anActorIsImportedAsAClass` |
| `untested-type-brings-its-imports` | dependency-types | killed | `onlyAWrittenTestNeedsItsImports` |
| `clashing-module-is-imported` | dependency-types | killed | `aWholeModuleWithANameOfTheTargetIsLeftOut` |
| `module-in-a-name-is-not-imported` | dependency-types | killed | `anExtensionThatNamesItsModuleNeedsAllOfIt` |
| `ambiguous-extension-is-silent` | dependency-types | killed | `anExtensionOfATypeThatMayBeEitherIsSkipped` |
| `two-equal-aliases-are-ambiguous` | dependency-types | killed | `twoModulesThatNameOneTypeOfAThirdAgree` |
| `aliases-are-compared-by-their-text` | dependency-types | killed | `twoAliasesOfOneTypeAreOneName` |
| `alias-around-a-type-is-passed-over` | dependency-types | killed | `aTypeInsideAnAliasIsThatModules` |
| `qualified-name-stops-at-the-module` | dependency-types | killed | `aModuleStandsForTheOnesItPassesOn` |
| `extension-stops-at-the-module` | dependency-types | killed | `anExtensionOfWhatAModulePassesOnKnowsTheDeclaration` |
| `module-before-an-extended-name-stays` | dependency-types | killed | `anExtensionThatNamesItsModuleIsOfThatModulesType` |
| `type-called-like-its-module-is-the-module` | dependency-types | killed | `aTypeCalledLikeItsModuleComesBeforeTheModule` |
| `own-type-does-not-keep-the-module` | dependency-types | killed | `anExtensionThatNamesItsModuleNeedsAllOfIt` |
| `module-before-an-extended-name-is-forgotten` | dependency-types | killed | `anExtensionThatNamesItsModuleIsOfThatModulesType` |
| `type-named-by-its-module-is-used-elsewhere` | dependency-types | killed | `anExtensionThatNamesItsModuleNeedsAllOfIt` |
| `one-exported-name-passes-on-the-module` | dependency-types | killed | `aNameThatIsPassedOnByItselfIsTheOnlyOne` |
| `one-exported-name-is-not-passed-on` | dependency-types | killed | `aNameThatIsPassedOnByItselfIsTheOnlyOne` |
| `suppressed-test-is-in-the-way` | dependency-types | killed | `aTestThatIsTurnedOffIsNotInTheWay` |
| `dependencys-character-is-imported` | dependency-types | killed | `aTypeCalledLikeABuiltInOneIsNotImported` |
| `type-inside-an-unclear-one-is-tested` | dependency-types | killed | `aTypeInsideOneThatMayBeEitherIsSkipped` |
| `gen-of-another-module-is-lost` | dependency-types | killed | `aGenOfAnotherModuleBringsThatModule` |
| `gen-of-another-module-is-not-imported` | dependency-types | killed | `aGenOfAnotherModuleBringsThatModule` |
| `gen-of-any-module-counts` | dependency-types | killed | `aGenOfAnotherModuleBringsThatModule` |
| `extension-hides-a-dependencys-type` | dependency-types | killed | `anExtensionElsewhereDoesNotHideTheType` |
| `sendable-warning-forgets-nonisolated` | macro-sendable | killed | `aNonisolatedClassIsWarnedAboutInAnyTarget` |
| `sendable-warning-for-a-preconcurrency-class` | macro-sendable | killed | `aPreconcurrencyClassIsNotWarnedAbout` |
| `underscored-attribute-is-always-swifts` | macro-sendable | killed | `aClassThatMayBeSendableIsNotWarnedAbout` |
| `kit-invariants-may-be-sendable` | macro-sendable | killed | `aNameInTheListDoesNotSilenceIt` |
| `interaction-macro-warns-without-a-test` | macro-sendable | killed | `aGenericClassIsOnlyToldThatItIsGeneric` |
| `sendable-warning-in-swift-5-mode` | macro-sendable | killed | `aBuildThatMayWorkIsNotWarnedAbout` |
| `sendable-warning-for-an-unknown-build` | macro-sendable | killed | `aBuildThatMayWorkIsNotWarnedAbout` |
| `sendable-warning-ignores-default-isolation` | macro-sendable | killed | `aBuildThatMayWorkIsNotWarnedAbout` |
| `sendable-warning-ignores-attributes` | macro-sendable | killed | `aClassThatMayBeSendableIsNotWarnedAbout` |
| `sendable-warning-ignores-the-main-actor` | macro-sendable | killed | `aClassThatMayBeSendableIsNotWarnedAbout` |
| `sendable-warning-trusts-unknown-names` | macro-sendable | killed | `aClassThatMayBeSendableIsNotWarnedAbout` |
| `sibling-macros-do-not-warn-about-sendable` | macro-sendable | killed | `everyMacroWarnsAndWritesTheTest` |
| `interaction-macro-does-not-warn-about-sendable` | macro-sendable | killed | `everyMacroWarnsAndWritesTheTest` |
| `suite-macro-does-not-warn-about-sendable` | macro-sendable | killed | `everyMacroWarnsAndWritesTheTest` |
| `suite-macro-warns-twice-about-sendable` | macro-sendable | killed | `aClassWithoutAGeneratorIsWarnedAboutOnce` |
| `documented-class-is-not-sendable` | macro-sendable | killed | `theExampleInTheDocsIsTheOneThatCompiles` |
| `run-keeps-its-token-alive` | escapes | killed | `aRunWhoseTasksHaveFinishedDoesNotWait` |
| `newer-outside-task-is-claimed` | escapes | killed | `anOutsideTaskNewerThanTheRunIsNotTheRuns` |
| `ended-runs-tasks-are-not-remembered` | escapes | killed | `aRunsTasksAreOutsideOnesOnceItHasEnded` |
| `run-without-a-root-loses-outside-tasks` | escapes | killed | `nothingIsForgottenWhileARunHasNoRootYet` |
| `outside-tasks-have-no-limit` | escapes | killed | `theOldestTaskIsDroppedPastTheLimit` |
| `outside-tasks-outlive-every-run` | escapes | killed | `tasksOlderThanEveryLiveRunAreForgotten` |
| `outside-tasks-are-not-pruned` | escapes | killed | `tasksOlderThanEveryLiveRunAreForgotten` |
| `leftovers-are-not-waited-for` | escapes | killed | `aTaskLeftBehindThatIsAwayIsAnEscape` |
| `task-ending-elsewhere-goes-unnoticed` | escapes | killed | `aTaskTheRunNeverClaimedIsSeenToFinishElsewhere` |
| `parked-task-counts-as-away` | escapes | killed | `aTaskLeftParkedIsNotAnEscapeAndIsReported` |
| `run-forgets-its-tasks-before-it-waits` | escapes | killed | `aTaskLeftBehindThatIsAwayIsAnEscape` |
| `escaped-run-does-not-wait-for-its-body` | escapes | killed | `anEscapedBodyFinishesInTheRun` |
| `leftovers-sleeper-stays-parked` | escapes | killed | `aTaskThatComesBackFinishesBeforeTheRunReturns` |
| `leftovers-are-traced` | escapes | killed | `workThatComesBackIsNotInTheTrace` |
| `wait-for-leftovers-has-no-allowance` | escapes | killed | `theTrialsOfACheckShareOneAllowance` |
| `allowance-is-never-used-up` | escapes | killed | `theTrialsOfACheckShareOneAllowance` |
| `checks-set-no-allowance` | escapes | killed | `eachCheckSetsAnAllowance` |
| `trip-to-main-actor-goes-unnoticed` | escapes | killed | `aTripToMainActorNeedsNoWindow` |
| `hook-replaces-a-foreign-main-executor-hook` | escapes | killed | `aHookInTheMainExecutorsSlotIsLeftAlone` |
| `hook-removes-a-foreign-main-executor-hook` | escapes | killed | `aHookThatReplacedTheMainExecutorsIsLeftInPlace` |
| `main-executor-hook-removed-while-runs-remain` | escapes | killed | `theMainExecutorsSlotIsFilledWhileARunIsActive` |
| `unfinished-task-is-not-in-the-report` | escapes | killed | `aTaskLeftParkedIsNotAnEscapeAndIsReported` |
| `deadlock-names-the-default-window` | escapes | killed | `aDeadlockNamesTheWindowOfItsOwnRun` |
| `teardown-excuses-nothing` | escapes | killed | `aSleeperWokenByTeardownMayLeave` |
| `asking-for-main-actor-counts-as-going` | escapes | killed | `castingToAConformanceOfMainActorsIsNoTrip` |
| `escape-uses-up-the-allowance` | escapes | killed | `aWaitThatFindsAnEscapeIsFree` |
| `outside-tasks-child-is-claimed` | escapes | killed | `aTaskStartedByAnOutsideTaskIsNotTheRuns` |
| `older-task-is-not-known-as-outside` | escapes | killed | `aTaskStartedByAnOutsideTaskIsNotTheRuns` |
| `outside-tasks-grandchild-is-claimed` | escapes | killed | `aTaskStartedByAnOutsideTaskIsNotTheRuns` |
| `own-task-stays-an-outside-one` | escapes | killed | `anOwnTaskFirstSeenComingBackIsAnEscape` |
| `clock-does-not-show-whose-a-task-is` | escapes | killed | `anOwnTaskFirstSeenComingBackIsAnEscape` |
| `own-task-resumed-by-an-outside-one-is-an-escape` | escapes | killed | `anOwnTaskResumedByAnOutsideOneIsStillTheRuns` |
| `own-task-at-work-outside-goes-unnoticed` | escapes | killed | `anOwnTaskAtWorkOutsideTheRunIsAnEscape` |
| `outside-task-is-given-the-stand-in` | escapes | killed | `anOutsideTaskIsGivenTheRealExecutor` |
| `stand-in-fails-main-actors-checks` | escapes | killed | `anActorThatKeepsItPassesItsOwnChecks` |
| `trip-is-blamed-on-the-run-of-the-thread` | escapes | killed | `aTaskOfAnEndedRunGoesBackToMainActor` |
| `outside-tasks-start-on-main-actor-is-blamed` | escapes | killed | `anOutsideTaskUsesAnActorThatKeepsIt` |
| `detached-tasks-start-on-main-actor-goes-unnoticed` | escapes | killed | `anOwnTaskThatUsesAnActorThatKeepsItIsAnEscape` |
| `isolated-deinit-counts-as-a-trip` | escapes | killed | `anOperatorWhoseValuesHaveAnIsolatedDeinitPasses` |
| `main-actor-does-not-show-whose-a-task-is` | escapes | killed | `anOwnTaskFirstSeenComingBackIsAnEscape` |
| `another-live-runs-task-counts-as-the-runs` | escapes | killed | `aTaskStartedByAnotherLiveRunsTaskIsNotTheRuns` |
| `waiting-on-after-an-escape-is-free` | escapes | killed | `waitingOnAfterAnEscapeHasAnAllowance` |
| `root-takes-the-callers-priority` | own-tests | killed | `theOrderDoesNotDependOnTheCallersPriority` |
| `root-starts-on-the-runs-thread` | own-tests | killed | `theBodyAndItsTasksSeeTheCallersValues` |
| `laws-obey-cancellation` | own-tests | killed | `aLawCheckThatIsCancelledKeepsItsVerdict` |
| `cancelled-run-goes-on` | own-tests | killed | `aLoopThatYieldsIsStopped` |
| `cancelled-run-waits-on` | own-tests | killed | `aBodyThatIsStuckIsStopped` |
| `stopped-body-is-not-wound-up` | own-tests | killed | `whatABodyRecordsAsItIsStoppedIsNotTheReason` |
| `woken-sleeper-is-not-wound-up` | own-tests | killed | `aTimeoutWokenAtTheEndFailsNothing` |
| `matcher-keeps-the-issues` | own-tests | killed | `whatIsRecordedStillCountsAgainstTheTest` |
| `warnings-stop-the-orders` | own-tests | killed | `aWarningFailsNothing` |
| `winding-up-is-not-excused` | own-tests | killed | `aTimeoutWokenAtTheEndFailsNothing` |
| `winding-up-starts-as-the-body-returns` | own-tests | killed | `anExpectationInATaskNobodyWaitsForCounts` |
| `orders-go-on-after-a-failure` | own-tests | killed | `itStopsAtTheFirstOrderThatFails` |
| `default-order-is-skipped` | own-tests | killed | `itTriesTheDefaultOrderAndThenEachSeed` |
| `seeds-start-at-zero` | own-tests | killed | `itTriesTheDefaultOrderAndThenEachSeed` |
| `negative-number-of-seeds-traps` | own-tests | killed | `aNegativeNumberOfSeedsIsRefused` |
| `replay-runs-the-default-order` | own-tests | killed | `aReplayTriesItsSeedAlone` |
| `orders-forget-the-threading-model` | own-tests | killed | `aReplayTriesItsSeedAlone` |
| `orders-share-no-allowance` | own-tests | killed | `aTaskThatIsMeantToWaitPasses` |
| `unfinished-task-passes` | own-tests | killed | `aTaskLeftWaitingFails` |
| `unfinished-task-is-always-refused` | own-tests | killed | `aTaskThatIsMeantToWaitPasses` |
| `cancelled-task-tries-an-order` | own-tests | killed | `aCancelledTaskTriesNoOrder` |
| `cancellation-reads-as-a-failure` | own-tests | killed | `noOrderFollowsTheOneThatIsCancelled` |
| `nested-message-is-wrapped` | own-tests | killed | `aCallInsideAnotherIsRefusedInItsOwnWords` |
| `error-after-an-expectation-is-lost` | own-tests | killed | `anErrorAfterAnExpectationThatFailed` |
| `failed-requirement-is-told-twice` | own-tests | killed | `aRequirementThatFails` |
| `issue-hides-the-escape` | own-tests | killed | `workThatLeavesCannotBeJudged` |
| `escape-reads-as-a-failure` | own-tests | killed | `aTestThatLeftTheSimulation` |
| `actors-job-counts-as-a-hop` | own-tests | killed | `aSeedIsOneOrderWhateverTheMemoryIsUsedFor` |
| `call-forgets-the-threading-model` | own-tests | killed | `aSeededOrderWithOneThreadAndFixedHashing` |
| `call-forgets-the-unfinished-tasks` | own-tests | killed | `aSeededOrderWithOneThreadAndFixedHashing` |
| `message-forgets-the-hashing` | own-tests | killed | `aSeededOrder` |
| `replay-forgets-the-unfinished-tasks` | own-tests | killed | `aReplayAllowsSuchATaskToo` |
| `skip-reads-as-a-failure` | own-tests | killed | `testASkipInTheBodyArrivesUnchanged` |
| `polling-task-is-only-woken` | own-tests | killed | `aLoopOnTheClockThatEndsWhenCancelledDoesNotCount` |
| `laws-sleepers-are-cancelled` | own-tests | killed | `withoutAReportATaskIsWokenAndNotCancelled` |
| `shared-actor-names-a-seed` | own-tests | killed | `aTestThatSharesAnActorWithAnother` |
| `shared-actor-gets-the-usual-advice` | own-tests | killed | `aTestThatSharesAnActorWithAnother` |

The first four blind a Strict-tier law by making its `property:` closure return
`true` unconditionally; the planted violator sails through, and the detection
test that demanded it be caught goes red. All four verified killed.

`comparable-irreflexivity-always-holds` is the same shape, and
`comparable-irreflexivity-stated-as-reflexive-lte` is a variant worth having: it
does not blind the law but **restates** it, as `x <= x`. That spelling is
equivalent whenever `<=` is derived from `<`, so it still catches the planted
violator — and still breaks the law, because NaN's `<=` is IEEE-754's and false,
so it fails every `Double`. Only a test over NaN tells the two spellings apart.

**Four `law-detection` mutants guard `BinaryFloatingPoint.convertingFromIntegerExactness`.**
Two bring back a call to `Int(exactly:)` that stops the process, once in the law and once
in its report. Their test runs in a process of its own. The other two make the guard
against that call too wide, so that it fails `Double`.

**Four more guard how far the collection laws read** (issue #187). With a fixed limit a
correct collection of more than 100,000 elements is reported. With `count` as the limit
an element past it is missed. The other two ask for `count` too early, which changes the
verdict on small collections whose `count` is broken.

**Eleven more guard what the round trip of `remove(at:)` and `insert(_:at:)` makes of
elements that join** (issue #188), as characters of a `String` can. Three report a correct
type. Seven let a wrong type pass. `round-trip-inserts-past-the-end` stops the test run.

**Eight more guard how far the iterator laws read** (issue #185). Four report a correct
sequence, or ignore the limit the caller set. `iterator-law-accepts-an-endless-sequence`
blames the wrong law, and `termination-law-gives-up-early` lets a wrong sequence pass. The
last two change no verdict, and read far more of an endless sequence than they should.

**Three more blind the `CaseIterable` law** (issue #186): to a case left out of
`allCases`, to a case listed twice, and to an empty list.

**Eight more guard the overflow flags of integers** (issue #192). Five let a type pass
whose flag is missing, always or for some operands. The other three report a type whose
flags are right.

**The `enumeration-machinery` shape is different, and deliberately so.** A law
mutant asks *does the suite still catch this bug?* A machinery mutant asks *does
the harness still tell the truth about what it did?* — which is the failure mode
`SpaceCoverage` exists to prevent, and it does not show up as an uncaught
violator. Four of the six degrade a **claim** rather than a check:
`prefix-forgets-full-count` makes a truncated walk report complete coverage,
`coverage-complete-off-by-one` makes a complete walk deny it,
`formatter-offers-a-seed-for-a-walk` hands back a replay handle that means
nothing, and `map-collapses-size-buckets` discards the ordering contract while
every case still walks. Each leaves the suite green in every other respect. The
other two, `product-orders-row-major` and
`walk-does-not-stop-at-first-failure`, take away minimality — the first failure
found stops being the smallest failure that exists — which is the property the
whole design turns on and which no assertion about pass/fail would notice.
All six verified killed.

Two later ones (issue #171) are of the first kind, for a space built from a
shortened one. `sequences-forget-the-full-count` counts only the sequences it
kept, and `emptied-product-claims-the-whole-space` calls 0 of 0 cases complete.

**`algebraic-walk` is a third shape, and it targets the chain rather than a
law.** Each of the six algebraic suites now has a sampled and a walked entry
delegating to one assembler, and the risk that shape carries is that the two
stop agreeing about *which laws run*. All three mutants leave every law passing
and every result reporting a complete walk, while quietly changing the set:
`.all` and `.ownOnly` swapped, a chain that skips `CommutativeMonoid`, and a
Ring that runs left-distributivity twice and right-distributivity never. The
last is the reason `ringWalkCoversEveryLaw` asserts law *names* — the result
count is still eleven.

**A gap this corpus found — and we then closed.** Blinding `Equatable.symmetry`
originally *survived*: the only asymmetric planted violator
(`PriorityCompareEquatable`, whose `==` is `>`) also breaks reflexivity, and
`detectsAsymmetricEquality` asserts merely "some `Equatable.` law," so reflexivity
kept catching it — the symmetry arm was never independently pinned. The fix added
`SymmetryOnlyEquatable` (a `>=` type that is reflexive, transitive, and
negation-consistent, so symmetry is its *only* broken law) and
`detectsSymmetryOnlyEquality`, which asserts the specific `Equatable.symmetry`
violation. With those in place the symmetry mutant is caught — the mutation suite
exposing a law arm that no test pinned, and driving the fix.

**`expression-layout` guards where emitted code lands, not whether it works.**
`ExpressionLayout` has every site that places a multi-line generator add only
its own column. Each of these five patches makes one site forget its column or
add another's, and every one still emits code that compiles and runs: the
defect is only that a `.map` or a `Gen.oneOf(` case lands somewhere a reader
would not put it. `stub-splices-without-its-column` is issue #90's defect
itself. `nested-zip-bakes-column-twelve` restores the old absolute convention
on the one line whose test once checked only `hasPrefix`.

**`backend-seam` guards the two sampling requirements of `PropertyBackend`
(4.13.0).** Each default bridges a `Xoshiro`, a value type, through an
`inout any SeededRandomNumberGenerator`, and both mutants that drop the
write-back leave every law passing: the trials just keep redrawing their first
input. The killers compare the draws with values pinned on `main` before the
change. `per-trial-driver-bypasses-the-backend` keeps every result's backend
identifier while running the default backend, so only a backend that counts
its calls and draws from its own generator sees it.
`replaced-generator-continues-unseeded` breaks the fallback for a closure that
swaps the generator for another type: the run goes on, but no longer replays.
A further fault, a
`DrawingPropertyBackend` that implements neither requirement with the trap
removed, is not kept: the async defaults then recurse on the heap, never
overflow the stack, and hang the runner. `implementingNeitherRequirementTraps`
covers the trap instead. `zero-seed-is-used-as-given` hands `Xoshiro` a seed
of zeros, which it can never leave. Its killers draw from ranges of a power of
two, since any other range hangs.

**`replay-fingerprint` guards `LawCheckOptions.scheduling` in the replay
fingerprint (M3).** `Environment.scheduling` records the strategy only in a
suite that honours it, the drivers and the validator share
`Environment.current(options:)`, and every relaxation requires the strategy to
match. None of the three mutants changes a FIFO run, so no existing test
notices: each lets a seed replay under the wrong strategy, or marks a sync
law's fingerprint with a strategy that played no part.

## Adding a mutant

1. Make the buggy edit; 2. `git diff -- <file> > mutants/patches/<id>.patch`;
3. `git checkout -- <file>`; 4. add an entry to `manifest.json`.

**`space-sampling` is a fourth shape, and it guards a claim no law can make.**
A space's value is that it reaches configurations a construction-path generator
never produces — and nothing about a passing law says whether that happened.
`layout-space-never-prepends` is the sharpest of the corpus for that reason:
`DequeLayouts` still enumerates 107 arrangements, still reports its size, still
drives every `Deque` law to a pass — and builds every one of them by appending,
so the head never moves and not one is wrapped. It closes exactly nothing while
looking identical to the version that closes the gap. Only a test that measures
the wrapped fraction can tell them apart.

**`carrier-walk` is the fifth shape, and two of its three mutants are about
cost or honesty rather than correctness.** `carrier-run-ignores-the-per-carrier-budget`
multiplies a caller's outer budget by the carrier count — every law still
passes, it just costs a hundred times more than the call implies, which is
precisely what the separate `perCarrier` parameter exists to prevent.
`carrier-coverage-always-reports-complete` lets a walk that stopped at the
eighth of eleven carriers claim it covered everything. Neither would be noticed
by any assertion about pass or fail.

**Four more `carrier-walk` mutants guard a suite that throws (2026-11-24).** A
suite that throws anything but a violation tested nothing for that carrier, so
the walk stops there with `CarrierSuiteError`. `carrier-suite-error-swallowed`
is the old behaviour: the carrier counts as visited with no results, and a suite
that throws for every carrier passes. `carrier-walk-continues-past-a-throwing-suite`
is the subtle one: it throws the first error at the end, so the error still
names the right carrier, and only `theWalkStopsAtTheThrowingCarrier`, which
records the carriers visited, tells them apart. `carrier-suite-error-wraps-control-flow`
wraps cancellation and Swift Testing's own errors too, so `Test.cancel()` fails
the test and a failed `#require` is recorded twice.

**Five more guard the warnings of a walk (2026-12-24, issue #164).** The checks
in a suite record their own, and the walk must neither repeat them nor leave the
carrier out. `carrier-suite-loses-strict-enforcement` is the one that passes a
broken type: the suite is the caller's code and may not return the failure.

**Two guard what a walk's violation says about the laws that passed (2026-12-25).**
`carrier-violation-claims-the-passes` lists laws that some carrier was never
checked for, and a caller that trusts the list would forget a real failure.
`carrier-walk-drops-passes-beside-a-failure` is the opposite loss. Two more keep a real
failure from being hidden: by a carrier that refused to check the law, and by a
full list that leaves it out.

**Two guard whose counterexample a walk reports (2026-12-27).** With
`carrier-vacuous-pass-hides-a-refutation`, a carrier on which a law never applied hides
the counterexample from a later one. `carrier-vacuity-judged-by-the-total` does so only
when the law applied and passed on a carrier in between. No verdict changes.

**`budget-naming` guards a migration, which is a different risk again.**
`deprecated-exhaustive-loses-its-argument` is the one worth reading: the
deprecated `exhaustive(_:)` shim ignores its argument and always yields the
10 000 tier, so a call site that said `.exhaustive(500)` silently runs twenty
times the trials it asked for. **A deprecation that changes behaviour rather
than only its spelling is the classic migration hazard**, and it is invisible to
every law — they all still pass, just slower. Only a test that reads the shim's
result can see it.

**`rare-antecedent` guards the two remedies for a law whose antecedent a wide
generator does not reach**: the count that says the law never applied, and the
walk that makes it apply. None of these mutants changes a verdict.
`comparable-antisymmetry-never-counts` leaves the count at zero however often
the law applied, which is worse than no count, because zero is the number that
tells a reader to distrust the pass. `walked-comparable-drops-inherited-laws`
walks Comparable's own laws and silently skips the inherited `Equatable` ones,
whose transitivity needs equal values exactly as antisymmetry does. The two
`applications-` mutants (issue #166) make the count wrong only when the law fails.

**`equal-value-pooling` guards an opt-in whose failure modes are cost and
honesty more than verdicts.** Pooling exists to find the equal pairs a budget's
draws already contain, and most of these mutants keep every planted bug in the
fixtures caught or every correct type passing while breaking something else.
`pool-compares-only-the-previous-draw` still pools, still reports a pool, and
compares 999 pairs where it claims to compare 499 500. `every-binary-law-pools`
and `default-pairing-pools` change no verdict at all — they make the quadratic
path run where nobody asked for it, which only a test of *which laws pooled*
can see. `pooled-run-ignores-the-seed` hands back a seed that redraws a
different pool. The two chain mutants are the ones a detection rate would miss
for a long time: each drops one of the two orders in which a chain's members
can arrive, so a pool still finds most chains, and only a scripted draw order
pins both.

**`virtual-time` guards the scheduler the timed laws stand on.** Each mutant leaves
`runInVirtualTime` working well enough to drive a simple pipeline. What it takes
away is one of the guarantees that make the timed laws mean anything.
`scheduler-wakes-sleepers-before-quiescence` re-plants the defect that hung
`PropertyLawAsyncTests` under `TestClock`: time moves while a job is still
runnable. `hook-diverts-nothing` is the capture failure an executor preference
would have had, since `debounce`'s own `Task {}` does not inherit one. Both are
killed by the same test, a source that burns 2 ms of CPU before each sleep, which
stands in for a descheduled thread on a loaded machine. Neither mutant hangs. The
scheduler reports each as a deadlock, which is the other half of the fix.
`virtual-clock-breaks-ties-by-latest-registration` is the one no law could catch.
Newest-first is as deterministic as oldest-first, so the determinism law still
holds. Only the test that reads the documented order notices.
`cancellation-law-ignores-promptness` guards the check that replaced "a hang is
the failure". Virtual time keeps advancing while anything sleeps, so without that
check a sleep that ignores cancellation is woken later, sees a prefix of the
source, and passes.

**`inherited-options` guards what a parent suite is handed, not what it
checks.** Under `laws: .all` a suite runs its parent's laws with the caller's
options rebased: only who reports the failures should change
(`leavesReportingToCaller`). `inherited-check-reports-too` rebases `enforcement`
instead, as the collector did until issue #164. `collector-drops-allow-nan`
resets `allowNaN` in `collectingInheritedLaws`. It *survived* every test until
`checkBinaryFloatingPointPropertyLaws` stopped rebuilding its own options from
the outer `allowNaN`, because that rebuild put back the very field the
collector had dropped, and it is the only chain where the field matters.
`binary-float-rebuild-drops-allow-nan` brings back the call-site rebuild without
`allowNaN`. Both are killed by the same test, which asserts that the five
NaN-domain laws are present.

The removed rebuild also dropped `expectedReplayEnvironment` and
`replayRelaxation`. Reinstated exactly as it was, that mutant survives, and
this corpus deliberately does not include it. `runPropertyLawSuite` validates
the caller's full options before any inherited law runs, so the inner suite can
only re-check what has already passed. No test through the public API can see
that drop.

**`enforcement-reporting` guards what a check *says* when it does not throw.**
Under `.default` a sub-Strict violation is recorded as a Swift Testing warning,
and both halves of that are a claim: recorded, and only a warning. The first
mutant is the behaviour that shipped until 2026-10-07 — recorded at error
severity, failing the test it meant only to warn about — and it was invisible to
the suite then, because every test wrapped the violation in a bare
`withKnownIssue`, which absorbs an error as readily as a warning. The killers
now collect warnings through `recordedWarnings`, which lets errors and thrown
errors through. `default-enforcement-escalates-every-tier` is the sharpest:
against the original suite, all six tests whose purpose is "does not throw by
default" passed it, each absorbing the throw as a known issue.
`suppressed-violation-is-reported` and `strict-violation-is-also-recorded` would
survive a severity change made without its tests: a warning does not fail a
test, so "nothing is recorded" has to be asserted rather than assumed.
`unrun-law-reported-as-if-it-ran` (issue #165) is about the text of a report: a
law that ran no trials is called a pass and given a seed. So is
`unrun-law-judged-by-its-trials`, which is right for a single check and wrong
for a law refused on one carrier of a walk. `vacuous-pass-ignores-its-suppression` (issue #174)
reports a comparator law that never applied although the caller marked that as intended.

**`discovery-sendable`, `discovery-namesakes`, `discovery-summary` and
`discovery-usage` guard the discovery tool rather than the kit.** A law mutant leaves a planted violator
uncaught. These change what the tool writes for a scanned package, which shows
only when someone compiles or reads the generated file. Each was first run by
hand when its fix landed, on 2026-10-29, and is kept here so that a later change
to the scanner reruns it.

- **`discovery-sendable`** guards the rule that decides whether a `public` type
  is `Sendable`, since a suite for a type that is not cannot type-check. Nine of
  its ten mutants make the tool skip a type that is `Sendable`: a dropped seed,
  a qualifier left on, an actor judged by its inheritance clause. A skip loses
  coverage and fails nothing, so no other test notices.
  `sendable-seeds-ignore-shadowing` errs the other way. It vouches for a
  module's own `protocol Clock {}`, so the generated file does not compile.
- **`discovery-namesakes`** guards a type of the target against a dependency's
  of the same name. `namesakes-hide-nothing` brings back the Sitrep/Yams `Node`
  merge. In the others a name that means the target's type finds the
  dependency's, or something inside it. They were rewritten for issue #149, and
  five went, because the code they changed is gone.
- **`discovery-summary`** has one mutant, and no single scan shows it: it only
  makes two identical runs disagree. Its killer has ten tied buckets, so the
  mutant passes only if `Dictionary` happens to iterate them in name order.
- **`discovery-usage`** (2026-11-11, issue #89) guards the `--help` text, the
  one copy of the flag list a user reads and nothing compiles. Its mutant drops
  `--advisory` from the Options section, the flag a search of the whole text
  would still find inside `--advisory-min`. Two more faults were run by hand
  and not kept: a stale `--verbose` line fails `theOptionsListIsExactlyTheFlags`,
  and a `--dry-run` added to `ToolFlag` alone fails `everyFlagIsDocumented` and
  the plugin's parity test.

**`law-vocabulary` guards the names a user suppresses by.** A law's name is
written twice, where its suite emits it and as a case of its law enum. When the
two differ, a suppression that uses the case matches nothing and says nothing.
The mutant brings back one of the two names that were cut short until issue #190.

**`minimal-codec` guards what the `.minimal` codec keeps.** Each mutant drops part
of what a type wrote, reads it from the wrong place, or fails to carry it. No law
of the kit notices: the codec is what a law compares with, so a correct type is
reported instead (issues #183 and #184). `minimal-codec-bytes-nest` ends the test
run on a deep value, so its test compares how deeply the bytes nest instead. The two
`copied-for-each` mutants lose nothing. They bring back a cost that grew with the
square of the length, and their tests count how often the storage moves. Five err the other
way: with `minimal-codec-accepts-a-value-that-writes-nothing`,
`minimal-single-value-replaces-a-container`,
`minimal-second-single-value-replaces-the-first`,
`minimal-container-after-a-number-writes-nowhere` or
`minimal-super-encoder-conflict-goes-unseen`, a type can pass its check although
`JSONEncoder` refuses it, loses its data or stops the process. The two `minimal-refusal`
mutants lose nothing either: the type is refused, but the error points to the wrong cause.

**`field-comparison` guards how one field is compared after a round trip** (issue
#181), for `.partial(fields:)` and for the near-misses. Its mutants go wrong in both
directions: a lost field passes, or an unchanged one is reported.
`nan-search-follows-a-circle` overflows the stack, so it ends the test run instead of
failing its test by name.

**`derived-integer-range` guards how large the integers in a derived generator
are.** Two of its mutants bring the crash of issue #140 back and end their own
test run, and most of the others leave part of a type unbounded. No law notices
those until a type with that shape is checked. `integers-bounded-in-every-type`,
`semilattice-counts-as-adding` and `floating-point-counts-as-adding` err the
other way: every check still passes, on small values only.

**`recursive-helpers` guards the functions that make a type that contains itself**
(issue #142). Eight of its mutants leave a function out, call or name it wrongly,
declare it where it can clash, or write one that nothing calls, so the generated file
may not compile. The other six change how long the lists inside a function are.
`recursive-lists-keep-eight` changes no verdict, but a test that takes seconds then
takes minutes.

**`recursive-groups` guards types that lead back to each other** (issue #143). Most
of its mutants write a function, or a call to one, that doesn't compile or never
ends. `asked-types-count-as-used` and `bare-call-spends-the-budget` still give code
that runs: the first writes a function for nothing, the second makes flatter values.
`holders-of-endless-types-are-endless`, `endless-group-is-not-tried-again`,
`endless-types-have-no-way-out`, `way-out-stays-in-the-circle`,
`skipped-initializer-stays-skipped` and `unsure-ways-out-go-along` only change which
types get no generator, or why.

**`hash-distribution` guards what `Hashable.distribution` compares** (issue #179).
Two of its mutants report a correct type and one lets a hash that is always the same
pass. `distribution-compares-every-pair` changes no verdict, only the cost.

**`copy-laws` guards what the copy laws copy** (issue #193) **and whether a copy equals
its source** (issue #194), **and whom they blame for unequal probes** (issue #195), for
`ValueSemantic` and `DefensiveCopy`. Eleven of these mutants let a wrong type pass, most of
them because the fault shows only in a fresh value, only in a changed one, or only after
certain changes. Four err the other way: a correct class is reported, or a value gets more
changes than `length` allows, which ends the test run when a number overflows. The other
nineteen change only the report.

Seventeen more guard what the interleaving law makes of a change that can't be repeated,
such as one that stores a new `UUID`. Six report a correct type, nine miss a
leak or unequal probes, one names the wrong changes, and one stops the test run.

**`interaction-report` guards what a broken rule about interactions is reported as**
(issue #198), above all for an async reducer. No verdict changes. The report leaves out
the step, the action or the initial state at fault, or names the wrong one.

**`macro-errors` guards which macro an error names** (issue #196). The code the macros
write is the same. The error on something that isn't a type names another macro.

**`command-errors` guards what the discovery command says when it can't do its work**
(issues #157 and #162). One of its mutants makes a failed run look like one that worked.
The others hide what went wrong, name the wrong mistake, or miss one.

**`module-name` guards the name that a generated file imports its target by** (issue #134).
It differs from the target's own name when that has a hyphen, and most targets' names have none,
so a mistake here is easy to miss.

**`needs-equatable` guards which types get a check that compares values** (issue #122).
Some of its mutants write a check that doesn't compile, and others leave out one that does,
which nobody would notice. Two leave a check out without saying so, and two make `--advisory`
suggest a protocol that the type declares. In the last three the macro's warning comes too
often, never, or names the wrong checks.

**`untyped-properties` guards how a property written without its type gets one**
(issues #138 and #150). Three of its mutants leave such a property at one value in every
trial, which a passing test doesn't show. Most of the others write a call that doesn't
compile, often because a property wrapper or a name is read wrongly. Some turn down a type
that can be made, and a few change only what is said about one.

**`generic-types` guards which types can't be named without saying what a parameter is**
(issue #123). Half of its mutants write a test that doesn't compile, in discovery or in a
macro. The others leave out one that does, or give the wrong reason.

**`class-sendable` guards which classes get no check because they aren't `Sendable`**
(issue #126). One writes a check that doesn't compile, and most leave out one that does.
One lists a class that has nothing to check, and one makes `--advisory` suggest a protocol
that a skipped type declares.

**`dependency-types` guards what a generated file does with a dependency's type** (issue #149).
Half of its mutants get wrong which of several types a name means. The others call what a test
can't call, or write an `import` that is missing, isn't Swift, or makes a name ambiguous. Two of
them lose a generator that compiles, which no build shows.

**`macro-sendable` guards which classes a macro warns about because they aren't `Sendable`**
(issue #247). Most of its mutants warn about a class whose test compiles, which stops a build
with warnings as errors. The others say nothing about one whose test doesn't compile, or break
an example in the docs.

**`escapes` guards which work a virtual-time run reports as having left it** (issue #117).
Some of its mutants miss an escape, and others blame a run for work that isn't its own or that
teardown set off. `run-keeps-its-token-alive`, `wait-for-leftovers-has-no-allowance`,
`allowance-is-never-used-up`, `checks-set-no-allowance` and `waiting-on-after-an-escape-is-free`
change no verdict but make a check wait up to 100 ms in every trial. `outside-tasks-have-no-limit`,
`outside-tasks-outlive-every-run` and `outside-tasks-are-not-pruned` only let a table grow.
`stand-in-fails-main-actors-checks` stops the process. The rest touch
someone else's hook, the trace, or what a run says beside its verdict.

**`own-tests` guards `withJobOrders`** (issue #246). Some of its mutants pass a test that fails in
an order, or fail one that is right. Others run another order than the one asked for, or name the
wrong one in the message. `negative-number-of-seeds-traps` stops the process. `orders-share-no-allowance`,
`cancelled-run-goes-on` and `cancelled-run-waits-on` only take longer. `root-takes-the-callers-priority`,
`root-starts-on-the-runs-thread`, `laws-obey-cancellation` and `laws-sleepers-are-cancelled` change
what the laws do as well.
