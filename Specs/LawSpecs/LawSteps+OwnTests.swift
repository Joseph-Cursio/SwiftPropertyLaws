import Gherkin

/// The steps of the feature about running one's own async tests with `withJobOrders`.
extension LawSteps {
    static func defineOwnTestSteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the test body:") { world, context in
            try world.ownTests.show(context.docString().content)
        }
        try registry.define("the option allowsUnfinishedTasks is on") { world, _ in
            world.ownTests.allowsUnfinishedTasks = true
        }
        try registry.define("the test runs in the default order") { world, _ in
            try await world.ownTests.run(seeds: 0)
        }
        try registry.define("the test runs in the default order and {int} seeded ones") { world, context in
            try await world.ownTests.run(seeds: int(context.arguments[0]))
        }
        try registry.define("the seed in the message runs alone") { world, _ in
            try await world.ownTests.replay()
        }
        try registry.define("the test passes") { world, _ in
            let message = try world.ownTests.requireRun().message
            try expect(message == nil, "The test failed:\n\(message ?? "")")
        }
        try registry.define("the test fails with a message that mentions {string}") { world, context in
            let words = try string(context.arguments[0])
            let message = try world.ownTests.requireFailure()
            try expect(message.contains(words), "The message is:\n\(message)")
        }
        try registry.define("it took less than {int} seconds") { world, context in
            let limit = try int(context.arguments[0])
            let took = try world.ownTests.requireRun().took
            try expect(took < .seconds(limit), "It took \(took).")
        }
    }
}
