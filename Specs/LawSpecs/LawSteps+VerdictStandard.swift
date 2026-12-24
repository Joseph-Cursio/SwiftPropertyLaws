import Gherkin
import PropertyLawKit

/// The steps about which laws a check runs, shown on types of the standard library.
extension LawSteps {
    static func defineStandardTypeSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the {word} laws are checked on the standard type {word}") { world, context in
            try await checkStandardType(in: world, context.arguments, laws: .all)
        }
        let ownLaws = "the {word} laws are checked on the standard type {word} without the inherited ones"
        try registry.define(ownLaws) { world, context in
            try await checkStandardType(in: world, context.arguments, laws: .ownOnly)
        }
        try registry.define("the laws checked are {string}") { world, context in
            let run = try world.kit.requireRun()
            let names = try run.requireResults().map(\.protocolLaw)
            try expect(Set(names).count == names.count, "A law was checked twice: \(list(names)).")
            try expectEqual(countsByProtocol(names), string(context.arguments[0]), what: "The laws checked")
        }
    }

    private static func checkStandardType(
        in world: LawWorld,
        _ arguments: [ParameterValue],
        laws: LawSelection
    ) async throws {
        try expect(world.kit.fixture == nil, "The scenario shows a type, which this wouldn't check.")
        let name = "\(arguments[0].text) of \(arguments[1].text)"
        guard let check = StandardChecks.all[name] else {
            let known = list(StandardChecks.all.keys.sorted())
            throw StepFailure("There is no check called \(name). There are: \(known).")
        }
        let options = world.kit.options
        await world.kit.record { try await check(options, laws) }
    }

    /// `4 Equatable, 3 Hashable` for the names of four Equatable laws and then three Hashable ones.
    private static func countsByProtocol(_ names: [String]) -> String {
        var groups: [(name: String, count: Int)] = []
        for name in names.map({ String($0.prefix { $0 != "." }) }) {
            if groups.last?.name == name {
                groups[groups.count - 1].count += 1
            } else {
                groups.append((name, 1))
            }
        }
        return list(groups.map { "\($0.count) \($0.name)" })
    }
}
