import Gherkin
import PropertyLawKit

/// What a scenario about the law checks has set up: a type, the values to check it on, the options, and what the check
/// did.
final class KitWorld {
    /// The seed every scenario starts from, so that it draws the same values on every run. A scenario that depends on
    /// it says so.
    static let seed = Seed(
        stateA: 0x9E37_79B9_7F4A_7C15,
        stateB: 0xBF58_476D_1CE4_E5B9,
        stateC: 0x94D0_49BB_1331_11EB,
        stateD: 0xD6E8_FEB8_6659_FD93
    )

    private(set) var fixture: KitFixture?
    private(set) var inputs: KitInputs?
    var options = LawCheckOptions(seed: KitWorld.seed)
    private var lastRun: KitRun?

    /// Gives the scenario its type. A second would silently replace the first, so it fails.
    func show(_ source: String) throws {
        guard fixture == nil else {
            throw StepFailure("The scenario already has a type.")
        }
        let shown = try KitFixtures.named(KitFixture.typeName(in: source))
        try shown.requireSource(source)
        fixture = shown
    }

    /// Gives the scenario the numbers its values are made from.
    func make(from numbers: KitInputs) throws {
        guard inputs == nil else {
            throw StepFailure("The scenario already says what its values are made from.")
        }
        inputs = numbers
    }

    /// Checks the laws of `protocolName` on the scenario's type.
    func check(_ protocolName: String, laws: LawSelection) async throws {
        guard let fixture else {
            throw StepFailure("No type yet: \"Given the type:\" comes before this.")
        }
        guard let check = fixture.checks[protocolName] else {
            let known = fixture.checks.keys.sorted().joined(separator: ", ")
            throw StepFailure("\(fixture.typeName) has no \(protocolName) check here. It has: \(known).")
        }
        let current = options
        switch check {
        case let .fromNumbers(run):
            guard let inputs else {
                throw StepFailure("Nothing says which numbers the values are made from.")
            }
            await record { try await run(inputs, current, laws) }

        case let .ownValues(run):
            try expect(inputs == nil, "\(fixture.typeName) chooses its own values, so the numbers would go unused.")
            await record { try await run(current, laws) }
        }
    }

    /// Runs a law check and keeps what it returned, threw and recorded, for the `Then` steps.
    func record(_ check: () async throws -> [CheckResult]) async {
        lastRun = await KitRun(of: check)
    }

    func requireRun() throws -> KitRun {
        guard let lastRun else {
            throw StepFailure("No laws checked yet: a When step comes before this.")
        }
        return lastRun
    }
}
