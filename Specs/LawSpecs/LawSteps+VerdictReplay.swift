import Gherkin
import PropertyLawKit

/// The steps about running a check again, and about making a counterexample smaller.
extension LawSteps {
    static func defineReplaySteps(in registry: inout StepRegistry<LawWorld>) throws {
        try defineRecordedSetup(in: &registry)
        try registry.define("the {word} laws are checked again with the seed the error gives") { world, context in
            try startReplay(in: world)
            try await world.kit.check(context.arguments[0].text, laws: .all)
        }
        try registry.define(
            """
            the {word} laws are checked again with the seed and environment the error gives, on values made from \
            random numbers from {int} to {int}
            """
        ) { world, context in
            let first = try startReplay(in: world)
            world.kit.options.expectedReplayEnvironment = first.environment
            let name = context.arguments[0].text
            guard case let .fromNumbers(check) = world.kit.fixture?.checks[name] else {
                throw StepFailure("The type has no \(name) check that takes numbers.")
            }
            let options = world.kit.options
            let numbers = KitInputs.drawn(try range(Array(context.arguments.dropFirst())))
            await world.kit.record { try await check(numbers, options, .all) }
        }
        try registry.define("the law {string} fails as it did before, in the same trial") { world, context in
            let name = try string(context.arguments[0])
            guard let firstRun = world.verdicts.firstRun else {
                throw StepFailure("The laws were only checked once.")
            }
            let before = try result(for: name, in: firstRun)
            let now = try result(for: name, in: world.kit.requireRun())
            try expect(before.isViolation, "\(name) didn't fail before.")
            try expectEqual(now.outcome, before.outcome, what: "How \(name) failed")
            try expectEqual(now.trials, before.trials, what: "The trial in which \(name) failed")
        }
        try registry.define("the check refuses to run, as these differ: {string}") { world, context in
            let run = try world.kit.requireRun()
            guard let mismatch = run.otherError as? ReplayEnvironmentMismatch else {
                throw StepFailure("It didn't refuse. It threw \(run.thrown ?? "nothing").")
            }
            // `ReplayEnvironmentMismatch — <what>: <expected> → <actual>; <what>: ...`
            let body = mismatch.description.split(separator: " — ").dropFirst().joined()
            let differences = body.split(separator: "; ").map { String($0.prefix { $0 != ":" }) }
            try expectEqual(list(differences), string(context.arguments[0]), what: "What the error says differs")
        }
    }

    private static func defineRecordedSetup(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("no seed is chosen") { world, _ in
            world.kit.options.seed = nil
        }
        try registry.define("the seed is all zeros") { world, _ in
            world.kit.options.seed = Seed(stateA: 0, stateB: 0, stateC: 0, stateD: 0)
        }
        try registry.define("the seed was recorded with another backend") { world, _ in
            world.kit.options.expectedReplayEnvironment = recorded(backend: "another-backend")
        }
        try registry.define("the seed was recorded with another Swift version") { world, _ in
            world.kit.options.expectedReplayEnvironment = recorded(swiftVersion: "5.10")
        }
        try registry.define("the replay accepts any backend") { world, _ in
            world.kit.options.replayRelaxation = .matchSwiftVersionOnly
        }
        try registry.define("the replay accepts any Swift version") { world, _ in
            world.kit.options.replayRelaxation = .matchBackendOnly
        }
    }

    static func defineShrinkSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the {word} laws are checked, trying smaller numbers after a failure") { world, context in
            let name = "\(context.arguments[0].text) of \(world.kit.fixture?.typeName ?? "no type")"
            guard let check = ShrinkingChecks.all[name] else {
                let known = list(ShrinkingChecks.all.keys.sorted())
                throw StepFailure("There is no check that tries smaller numbers for \(name). There are: \(known).")
            }
            guard case let .drawn(numbers) = world.kit.inputs else {
                throw StepFailure("Trying smaller numbers needs values made from random numbers.")
            }
            let options = world.kit.options
            await world.kit.record { try await check(numbers, options) }
        }
        try registry.define("the first counterexample to {string} was {string}") { world, context in
            let name = try string(context.arguments[0])
            let result = try result(for: name, in: world.kit.requireRun())
            guard let first = result.shrunkFrom else {
                throw StepFailure("\(name) has one counterexample, which nothing made smaller.")
            }
            try expectEqual(first, string(context.arguments[1]), what: "The first counterexample to \(name)")
        }
    }

    /// Keeps the run that failed, and gives the options the seed its error text shows, as a reader would copy it.
    @discardableResult
    private static func startReplay(in world: LawWorld) throws -> CheckResult {
        let run = try world.kit.requireRun()
        guard let violation = run.violations.first else {
            throw StepFailure("The first check threw for no law, so there is no error to take a seed from.")
        }
        let label = "  Replay with seed: "
        let lines = PropertyLawViolation(results: [violation]).description.split(separator: "\n")
        guard let line = lines.first(where: { $0.hasPrefix(label) }),
              let seed = Seed(base64: String(line.dropFirst(label.count)))
        else {
            throw StepFailure("The error gives no seed to replay with.")
        }
        world.verdicts.firstRun = run
        world.kit.options.seed = seed
        return violation
    }

    /// An environment such as a result carries, this one but for what is given.
    private static func recorded(swiftVersion: String? = nil, backend: String? = nil) -> Environment {
        let current = Environment.current
        return Environment(
            swiftVersion: swiftVersion ?? current.swiftVersion,
            backendIdentity: backend ?? current.backendIdentity,
            generatorSchemaHash: current.generatorSchemaHash
        )
    }
}
