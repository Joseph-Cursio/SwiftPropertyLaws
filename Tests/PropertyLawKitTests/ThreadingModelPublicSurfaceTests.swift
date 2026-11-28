import PropertyLawKit
import Testing

/// Proves the threading option is reachable from the public surface.
/// **Intentionally uses plain `import PropertyLawKit`** (not `@testable`), as
/// `SchedulingStrategyPublicSurfaceTests` does: if `ThreadingModel`,
/// `LawCheckOptions.threading` or `Environment.threading` stop being public,
/// or the labelled initialisers callers already use stop compiling, this file
/// fails to build.
@Suite("ThreadingModel — public surface")
struct ThreadingModelPublicSurfaceTests {

    @Test
    func modelsAndTheirNamesArePublic() {
        let models: [ThreadingModel] = [.splitAtHops, .singleThreaded]
        #expect(models.map(\.description) == ["split-at-hops", "single-threaded"])
        #expect(models.map(\.identifier) == [nil, "single-threaded"])
        #expect(Set(models).count == 2)
    }

    @Test
    func optionsCarryTheModel() {
        var options = LawCheckOptions(budget: .sanity, scheduling: .seeded, threading: .singleThreaded)
        #expect(options.threading == .singleThreaded)
        options.threading = .splitAtHops
        #expect(options.threading == .splitAtHops)
        #expect(LawCheckOptions().threading == .splitAtHops)
        #expect(LawCheckOptions(budget: .sanity, scheduling: .seeded).threading == .splitAtHops)
    }

    @Test
    func environmentCarriesTheModel() {
        let old = Environment(
            swiftVersion: "6.2", backendIdentity: "backend", generatorSchemaHash: "hash", scheduling: "seeded/1"
        )
        let single = Environment(
            swiftVersion: "6.2", backendIdentity: "backend", generatorSchemaHash: "hash", scheduling: "seeded/1",
            threading: "single-threaded"
        )
        #expect(old.threading == nil)
        #expect(single.threading == "single-threaded")
        #expect(old != single)
        #expect(Environment.current.threading == nil)
    }
}
