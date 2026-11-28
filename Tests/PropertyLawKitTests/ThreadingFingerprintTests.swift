import Foundation
import PropertyBased
@testable import PropertyLawKit
import Testing

/// The kit side of `LawCheckOptions.threading`: the option, the fingerprint
/// field it feeds, the replay check, and the failure text.
///
/// The rule under test, the same as for `scheduling`: `Environment.threading`
/// records the model only when the suite honours it (`schedulingIsInEffect`),
/// stamping and checking share `Environment.current(options:)`, and the model
/// must match under every relaxation, FIFO included, since a seed runs
/// different jobs under each. Under the default, splitting at hops, and in
/// every suite that ignores the option, fingerprints and text are exactly what
/// they were before the option existed.
struct ThreadingFingerprintTests {

    private static let relaxations: [EnvironmentRelaxation] = [.exact, .matchBackendOnly, .matchSwiftVersionOnly]

    private static let seed = Seed(stateA: 1, stateB: 2, stateC: 3, stateD: 4)

    /// Options for a virtual-time suite, which honours the model.
    private static func inEffect(
        _ threading: ThreadingModel,
        scheduling: SchedulingStrategy = .fifo
    ) -> LawCheckOptions {
        var options = LawCheckOptions(budget: .sanity, scheduling: scheduling, threading: threading)
        options.schedulingIsInEffect = true
        return options
    }

    private static func verify(
        stored: Environment,
        actual threading: ThreadingModel,
        relaxation: EnvironmentRelaxation
    ) throws {
        var options = inEffect(threading)
        options.expectedReplayEnvironment = stored
        options.replayRelaxation = relaxation
        try ReplayEnvironmentValidator.verify(options)
    }

    // MARK: - The model type

    @Test func modelsHaveStableIdentifiersAndDisplayNames() {
        #expect(ThreadingModel.splitAtHops.identifier == nil)
        #expect(ThreadingModel.singleThreaded.identifier == "single-threaded")
        #expect(ThreadingModel.splitAtHops.description == "split-at-hops")
        #expect(ThreadingModel.singleThreaded.description == "single-threaded")
        #expect(ThreadingModel.splitAtHops != .singleThreaded)
    }

    @Test func optionsDefaultToSplittingAtHops() {
        #expect(LawCheckOptions().threading == .splitAtHops)
        #expect(LawCheckOptions(threading: .singleThreaded).threading == .singleThreaded)
    }

    // MARK: - Stamping

    /// The default stamps nothing, so a default run's fingerprint is the one
    /// it was before the option existed, under either strategy.
    @Test func theDefaultStampsNothing() {
        #expect(Environment.current(options: Self.inEffect(.splitAtHops))
            == Environment.current(backend: SwiftPropertyBasedBackend()))
        #expect(Environment.current(options: Self.inEffect(.splitAtHops, scheduling: .seeded)).threading == nil)
        #expect(Environment.current(options: Self.inEffect(.singleThreaded)).threading == "single-threaded")
        #expect(Environment.current(options: Self.inEffect(.singleThreaded, scheduling: .seeded))
            == Environment(
                swiftVersion: Environment.current.swiftVersion,
                backendIdentity: Environment.current.backendIdentity,
                generatorSchemaHash: Environment.current.generatorSchemaHash,
                scheduling: "seeded/1",
                threading: "single-threaded"
            ))
    }

    /// `.singleThreaded` set on a suite that does not honour it records nothing.
    @Test func singleThreadedNotInEffectRecordsNothing() {
        let options = LawCheckOptions(threading: .singleThreaded)
        #expect(Environment.current(options: options) == Environment.current(backend: options.backend))
    }

    /// A sync law run with `.singleThreaded` draws, fingerprints and reports
    /// exactly as under the default.
    @Test func aSyncLawUnderSingleThreadedKeepsItsFingerprintAndText() async {
        func run(_ threading: ThreadingModel) async -> CheckResult {
            await runUnaryLaw(
                "Threading.fails",
                generator: Gen<Int>.int(in: 0 ... 999),
                options: LawCheckOptions(budget: .sanity, seed: Self.seed, threading: threading),
                property: { $0 < 500 },
                formatCounterexample: { value, _ in "x = \(value)" }
            )
        }
        let split = await run(.splitAtHops)
        let single = await run(.singleThreaded)
        #expect(split.isViolation)
        #expect(single == split)
        #expect(ViolationFormatter.format(single) == ViolationFormatter.format(split))
        #expect(!ViolationFormatter.format(single).contains("threading"))
    }

    // MARK: - Checking

    @Test(arguments: relaxations)
    func eachModelReplaysUnderItself(relaxation: EnvironmentRelaxation) throws {
        for model in [ThreadingModel.splitAtHops, .singleThreaded] {
            let stored = Environment.current(options: Self.inEffect(model))
            try Self.verify(stored: stored, actual: model, relaxation: relaxation)
        }
    }

    @Test(arguments: relaxations)
    func aModelIsRefusedUnderTheOther(relaxation: EnvironmentRelaxation) {
        let split = Environment.current(options: Self.inEffect(.splitAtHops))
        let single = Environment.current(options: Self.inEffect(.singleThreaded))
        #expect(throws: ReplayEnvironmentMismatch.self) {
            try Self.verify(stored: split, actual: .singleThreaded, relaxation: relaxation)
        }
        #expect(throws: ReplayEnvironmentMismatch.self) {
            try Self.verify(stored: single, actual: .splitAtHops, relaxation: relaxation)
        }
    }

    // MARK: - Encoding

    @Test func theDefaultEncodesWithoutTheKeyAndSingleThreadedRoundTrips() throws {
        let split = Environment(swiftVersion: "6.2", backendIdentity: "backend", generatorSchemaHash: "hash")
        let splitJSON = try #require(String(data: JSONEncoder().encode(split), encoding: .utf8))
        #expect(!splitJSON.contains("threading"), "a default fingerprint must encode as it did before the field")
        let single = Environment(
            swiftVersion: "6.2", backendIdentity: "backend", generatorSchemaHash: "hash", threading: "single-threaded"
        )
        let roundTripped = try JSONDecoder().decode(Environment.self, from: JSONEncoder().encode(single))
        #expect(roundTripped == single)
    }

    @Test func jsonWithoutTheThreadingKeyDecodesAsSplittingAtHops() throws {
        let json = Data(
            #"{"swiftVersion":"6.2","backendIdentity":"backend","generatorSchemaHash":"hash","scheduling":"seeded/1"}"#
                .utf8
        )
        let decoded = try JSONDecoder().decode(Environment.self, from: json)
        #expect(decoded.threading == nil)
        #expect(decoded.scheduling == "seeded/1")
    }

    // MARK: - Mismatch description

    @Test func mismatchDescriptionNamesTheModelOnlyWhenItDiffers() {
        let split = Environment.current(options: Self.inEffect(.splitAtHops))
        let single = Environment.current(options: Self.inEffect(.singleThreaded))
        #expect(ReplayEnvironmentMismatch(expected: split, actual: single).description
            == "ReplayEnvironmentMismatch — threading: split-at-hops → single-threaded")
        #expect(ReplayEnvironmentMismatch(expected: single, actual: split).description
            == "ReplayEnvironmentMismatch — threading: single-threaded → split-at-hops")
        let seeded = Environment.current(options: Self.inEffect(.splitAtHops, scheduling: .seeded))
        #expect(!ReplayEnvironmentMismatch(expected: split, actual: seeded).description.contains("threading"))
    }

    // MARK: - Failure text

    private static func result(scheduling: String?, threading: String?) -> CheckResult {
        CheckResult(
            protocolLaw: "Lifetime.law",
            tier: .strict,
            trials: 7,
            seed: seed,
            environment: Environment(
                swiftVersion: "6.2", backendIdentity: "backend", generatorSchemaHash: "hash",
                scheduling: scheduling, threading: threading
            ),
            outcome: .failed(counterexample: "source = [1]; leaked")
        )
    }

    private static func replayLine(_ text: String) -> String? {
        text.split(separator: "\n").map(String.init).first { $0.contains("Replay with seed:") }
    }

    /// A FIFO single-threaded result names the model and no hashing note,
    /// which only a seeded order needs.
    @Test(arguments: [false, true])
    func fifoSingleThreadedTextNamesOnlyTheModel(deterministicHashing: Bool) {
        let text = ViolationFormatter.format(
            Self.result(scheduling: nil, threading: "single-threaded"), deterministicHashing: deterministicHashing
        )
        #expect(Self.replayLine(text) == "  Replay with seed: \(Self.seed.description) (threading: single-threaded)")
    }

    @Test func seededSingleThreadedTextNamesBothThenTheHashingNote() {
        let text = ViolationFormatter.format(
            Self.result(scheduling: "seeded/1", threading: "single-threaded"), deterministicHashing: false
        )
        #expect(Self.replayLine(text) == """
              Replay with seed: \(Self.seed.description) (scheduling: seeded/1; threading: single-threaded; \
            SWIFT_DETERMINISTIC_HASHING is not set to 1, so a replay may differ if the code under test iterates \
            a Dictionary or Set)
            """)
        let hashed = ViolationFormatter.format(
            Self.result(scheduling: "seeded/1", threading: "single-threaded"), deterministicHashing: true
        )
        #expect(Self.replayLine(hashed)
            == "  Replay with seed: \(Self.seed.description) (scheduling: seeded/1; threading: single-threaded)")
    }
}
