import Gherkin

/// The steps several features about discovery share.
extension LawSteps {
    static func defineDiscoverySteps(in registry: inout StepRegistry<LawWorld>) throws {
        try registry.define("the source file:") { world, context in
            try world.discovery.addSource(context.docString().content)
        }
        try registry.define("the source file {string}:") { world, context in
            try world.discovery.addSource(context.docString().content, named: string(context.arguments[0]))
        }
        try registry.define("the target depends on the module {word}, which has the source file:") { world, context in
            try world.discovery.addSource(context.docString().content, ofModule: context.arguments[0].text)
        }
        try registry.define("discovery writes these checks:") { world, context in
            let header = ["type", "checks"]
            let expected = try rows(of: context.dataTable(), header: header)
            let actual = GeneratedTest.checksByType(try world.discovery.run().tests)
            try expectEqual(
                rows: actual.map { [$0.type, list($0.checks)] },
                expected,
                what: "The checks",
                header: header
            )
        }
        try registry.define("discovery writes no check") { world, _ in
            let run = try world.discovery.run()
            try expect(!run.namedTypes().isEmpty, "Discovery found no type at all.")
            let written = GeneratedTest.checksByType(run.tests)
                .map { "\($0.type): \(list($0.checks))" }
            try expect(written.isEmpty, "It writes \(written.joined(separator: "; ")).")
        }
    }
}
