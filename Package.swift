// swift-tools-version: 6.1
import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "SwiftPropertyLaws",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .tvOS(.v17),
        .watchOS(.v10),
        .visionOS(.v1)
    ],
    products: [
        .library(
            name: "PropertyLawKit",
            targets: ["PropertyLawKit"]
        ),
        .library(
            name: "PropertyLawMacro",
            targets: ["PropertyLawMacro"]
        ),
        // PRD §5.7 generator-derivation strategist exposed as its own
        // shipped library so downstream tools (SwiftInferProperties M3+,
        // per its PRD §11) call into the shared priority order rather than
        // reimplementing it. The module's public surface is just the
        // strategist + its input/output value types — `KnownProtocol` and
        // `MemberwiseEmitter` stay `package`-scoped for now (M1 of the
        // SwiftInferProperties cross-validation work doesn't need either).
        // Exposed 2026-08-02 so SwiftInferProperties can call
        // `SequenceInitializerNormalizer` instead of porting it. That repo already carries a
        // hand-copied `MemberBlockInspector` ("mirrors the in-tree port the discovery plugin
        // uses"), and a second copy of the initializer-shape logic is exactly the cross-repo
        // drift that cost a day this same week. One implementation, two consumers.
        .library(
            name: "PropertyLawSyntaxSupport",
            targets: ["PropertyLawSyntaxSupport"]
        ),
        .library(
            name: "PropertyLawCore",
            targets: ["PropertyLawCore"]
        ),
        // v2.1.0 — Complex<RealType> generator helpers carved out as an
        // opt-in product so the main `PropertyLawKit` line keeps a zero
        // `swift-numerics` footprint. Consumers that need
        // `Gen<Complex<Double>>.edgeCaseBiased()` (SwiftInferProperties'
        // v1.42+ Phase-1 test-execution verify mode is the first) `import
        // PropertyLawComplex` explicitly.
        .library(
            name: "PropertyLawComplex",
            targets: ["PropertyLawComplex"]
        ),
        // Opt-in generators for swift-syntax node types. `swift-syntax` is
        // already a dependency of the macro and plugin targets, but it is *not*
        // in `PropertyLawKit`'s transitive set and this keeps it that way — the
        // same posture as `PropertyLawComplex`.
        .library(
            name: "PropertyLawSyntax",
            targets: ["PropertyLawSyntax"]
        ),
        // Phase 1 M0 of the collections/async workplan — swift-collections
        // law coverage carved out as an opt-in product (same posture as
        // `PropertyLawComplex`) so the main `PropertyLawKit` line keeps a
        // zero `swift-collections` footprint. M0 ships scaffolding + the
        // conformance audit; generators and law wiring land in M1+.
        .library(
            name: "PropertyLawCollections",
            targets: ["PropertyLawCollections"]
        ),
        // Minimal conformances — the weakest legal implementations of Sequence,
        // Collection and BidirectionalCollection, for running a law suite against
        // something that is not Array. Opt-in like the two above: it is a testing
        // aid, not part of the main PropertyLawKit line.
        .library(
            name: "PropertyLawMinimalTypes",
            targets: ["PropertyLawMinimalTypes"]
        ),
        // Phase 3 M1 of the collections/async workplan — async-tier-1 law
        // coverage for swift-async-algorithms, opt-in like the two above so
        // the main `PropertyLawKit` line keeps a zero async-algorithms
        // footprint. Tier 1 is clock-free (sync-model equivalence +
        // order-insensitive laws); Clock-parameterized laws are Phase 4.
        .library(
            name: "PropertyLawAsync",
            targets: ["PropertyLawAsync"]
        ),
        // A command plugin is usable from a dependent package only when it is
        // vended as a product. Without this, `swift package propertylawcheck
        // discover` worked in this repo alone, and every adopter following
        // the README got "Unknown subcommand".
        .plugin(
            name: "PropertyLawDiscoveryPlugin",
            targets: ["PropertyLawDiscoveryPlugin"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/x-sheep/swift-property-based.git", from: "2.0.0"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "603.0.0"),
        // Optional kit-side dep — used only by the `PropertyLawComplex`
        // target. The main `PropertyLawKit` line does not depend on it.
        .package(url: "https://github.com/apple/swift-numerics.git", from: "1.0.0"),
        // Optional kit-side dep — used only by the `PropertyLawCollections`
        // target. The main `PropertyLawKit` line does not depend on it.
        .package(url: "https://github.com/apple/swift-collections.git", from: "1.2.0"),
        // Optional kit-side dep — used only by the `PropertyLawAsync`
        // target. The main `PropertyLawKit` line does not depend on it.
        // The Phase 4 virtual-time laws once used swift-clocks' `TestClock`
        // and hung under load: its `advance` yields a fixed number of times
        // and cannot tell whether the tasks under test have reached their
        // next sleep. They now run on the target's own `VirtualClock`, whose
        // scheduler advances only when its queue is empty.
        .package(url: "https://github.com/apple/swift-async-algorithms.git", from: "1.0.0"),
        // Test-only: the Gherkin runner for the specs in Specs/. Only the
        // `LawSpecs` test target uses it, and it has no dependencies of its
        // own.
        .package(url: "https://github.com/Joseph-Cursio/SwiftGherkin.git", from: "0.1.0")
        // `swift-property-based` is the single property-based backend.
        // The PRD §4.5 `PropertyBackend` abstraction stays public — its
        // closure-level seam is non-leaky, and a future second backend can
        // drop in without protocol changes — but v1 deliberately ships a
        // single best-of-breed implementation rather than chasing parity
        // for its own sake.
    ],
    targets: [
        .target(
            name: "PropertyLawKit",
            dependencies: [
                .product(name: "PropertyBased", package: "swift-property-based")
            ]
        ),
        .testTarget(
            name: "PropertyLawKitTests",
            dependencies: [
                "PropertyLawKit",
                .product(name: "PropertyBased", package: "swift-property-based")
            ]
        ),

        // Shared core target. The §5.7 generator-derivation strategist is
        // exposed publicly via the `PropertyLawCore` product (added v1.6.0)
        // for downstream consumption by SwiftInferProperties M3+. The
        // PRD §4.3 `KnownProtocol` enum and the `MemberwiseEmitter`
        // text-renderer stay `package`-scoped — they're consumed only by
        // `PropertyLawMacroImpl` and `PropertyLawDiscoveryTool` inside this
        // package and aren't part of the shipped API contract.
        .target(
            name: "PropertyLawCore",
            dependencies: []
        ),
        .testTarget(
            name: "PropertyLawCoreTests",
            dependencies: [
                "PropertyLawCore",
                // Test-only. `PropertyLawCore` itself stays a dependency-free
                // leaf; the tests link the runtime engine so
                // `EmittedExpressionCompilesTests` can *execute* the very
                // expressions `GeneratorExpressionEmitter` emits. A string
                // assertion alone let a `.caseIterable` expression that could
                // never compile ship and stay green — see that file.
                .product(name: "PropertyBased", package: "swift-property-based")
            ]
        ),
        // `PropertyLawSyntaxSupport` had no test target of its own until 2026-08-02.
        // `MemberBlockInspector` is the single place initializer shapes are read, and its
        // behaviour decides whether a whole family of carriers derives or reports `.todo` —
        // measured, when the canonical `init<S: Sequence>` constructor turned out to be
        // invisible to Tier 6 across every swift-collections type.
        .testTarget(
            name: "PropertyLawSyntaxSupportTests",
            dependencies: [
                "PropertyLawSyntaxSupport",
                "PropertyLawCore",
                .product(name: "SwiftParser", package: "swift-syntax")
            ]
        ),
        // Shared SwiftSyntax helpers consumed by both the macro impl and the
        // discovery plugin. Leaf target depending only on PropertyLawCore +
        // SwiftSyntax (the parsing lib both already link) — deliberately not
        // SwiftCompilerPlugin/SwiftSyntaxMacros, so the discovery plugin keeps
        // its independence from PropertyLawMacroImpl (PRD §9 Decision 4) while
        // the `MemberBlockInspector` logic lives in exactly one place.
        .target(
            name: "PropertyLawSyntaxSupport",
            dependencies: [
                "PropertyLawCore",
                .product(name: "SwiftSyntax", package: "swift-syntax")
            ]
        ),
        // User-facing macro target — declarations only. Re-exports
        // PropertyLawKit so users importing PropertyLawMacro can call the
        // generated `checkXxxPropertyLaws` functions without a second import.
        .target(
            name: "PropertyLawMacro",
            dependencies: [
                "PropertyLawKit",
                "PropertyLawMacroImpl"
            ]
        ),
        // Compiler-plugin target hosting the macro implementation. Plugin
        // targets compile against swift-syntax and run during macro expansion.
        .macro(
            name: "PropertyLawMacroImpl",
            dependencies: [
                "PropertyLawCore",
                "PropertyLawSyntaxSupport",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                // The language mode a macro's code is compiled in.
                .product(name: "SwiftIfConfig", package: "swift-syntax")
            ]
        ),
        .testTarget(
            name: "PropertyLawMacroTests",
            dependencies: [
                "PropertyLawMacro",
                "PropertyLawMacroImpl",
                "PropertyLawKit",
                "PropertyLawCore",
                .product(name: "PropertyBased", package: "swift-property-based"),
                .product(name: "SwiftIfConfig", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax")
            ]
        ),

        // Whole-module discovery (PRD §5.3) — the cross-file form M1's
        // peer macro can't implement, delivered as a CommandPlugin that
        // walks all `.swift` files in a target and emits a generated test
        // file. The plugin is intentionally thin; the executable tool
        // does the actual SwiftSyntax work.
        .executableTarget(
            name: "PropertyLawDiscoveryTool",
            dependencies: [
                "PropertyLawCore",
                "PropertyLawSyntaxSupport",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax")
            ]
        ),
        .plugin(
            name: "PropertyLawDiscoveryPlugin",
            capability: .command(
                intent: .custom(
                    verb: "propertylawcheck",
                    description: """
                        Generate PropertyLawKit test files by walking a target's source files \
                        and detecting stdlib protocol conformances.
                        """
                ),
                permissions: [
                    .writeToPackageDirectory(reason:
                        "PropertyLawDiscoveryPlugin writes a generated test file (default: " +
                        "Tests/<Target>Tests/PropertyLawTests.generated.swift) listing the " +
                        "checkXxxPropertyLaws calls for each detected conformance."
                    )
                ]
            ),
            dependencies: [
                "PropertyLawDiscoveryTool"
            ]
        ),
        .testTarget(
            name: "PropertyLawDiscoveryToolTests",
            dependencies: [
                "PropertyLawDiscoveryTool",
                "PropertyLawCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax")
            ]
        ),
        // The plugin's argument parsing. A plugin target cannot be a
        // dependency, so this target compiles the plugin's two
        // `PackagePlugin`-free files itself, through symlinks into
        // `Plugins/PropertyLawDiscoveryPlugin`. It depends on the tool so the
        // argv the plugin forwards can be read back by the tool's own parser.
        .testTarget(
            name: "PropertyLawDiscoveryPluginTests",
            dependencies: ["PropertyLawDiscoveryTool"]
        ),

        // v2.1.0 — opt-in Complex<RealType> generator helpers. Lives in
        // its own product so `swift-numerics` stays out of the main
        // `PropertyLawKit` transitive dependency set. Depends on
        // `PropertyBased` for `Gen<T>` / `Generator<Value, Shrinker>` and
        // on `ComplexModule` for `Complex<Double>` itself.
        .target(
            name: "PropertyLawComplex",
            dependencies: [
                .product(name: "PropertyBased", package: "swift-property-based"),
                // `ComplexModule` brings `Complex<RealType>`; `RealModule`
                // brings `Double: Real`, which `Complex<Double>` requires.
                .product(name: "ComplexModule", package: "swift-numerics"),
                .product(name: "RealModule", package: "swift-numerics")
            ]
        ),
        .target(
            name: "PropertyLawSyntax",
            dependencies: [
                .product(name: "PropertyBased", package: "swift-property-based"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                // **Parsing, not hand-built nodes.** `SwiftSyntax`'s generated
                // initializers can assemble a tree, but covering the node kinds
                // that matter would mean bespoke construction code per kind, and
                // the result would carry synthetic trivia and hand-wired
                // parent/child links. A dozen source snippets parse into
                // hundreds of real nodes of dozens of kinds, which is exactly
                // the variety this generator exists to supply. `SwiftParser` was
                // already a dependency of the discovery tool and three test
                // targets; this is the first *shipped library* to link it, and
                // the product is opt-in precisely so that choice stays local.
                .product(name: "SwiftParser", package: "swift-syntax")
            ]
        ),
        .testTarget(
            name: "PropertyLawSyntaxTests",
            dependencies: [
                "PropertyLawSyntax",
                "PropertyLawKit",
                .product(name: "PropertyBased", package: "swift-property-based"),
                .product(name: "SwiftSyntax", package: "swift-syntax")
            ]
        ),
        .testTarget(
            name: "PropertyLawComplexTests",
            dependencies: [
                "PropertyLawComplex",
                .product(name: "PropertyBased", package: "swift-property-based"),
                .product(name: "ComplexModule", package: "swift-numerics"),
                .product(name: "RealModule", package: "swift-numerics")
            ]
        ),

        // Collections/async workplan Phase 1 — opt-in swift-collections law
        // coverage. Lives in its own product so `swift-collections` stays out
        // of the main `PropertyLawKit` transitive dependency set (the
        // `PropertyLawComplex` precedent). Depends on the five per-module
        // products rather than the `Collections` umbrella so each type's
        // module lineage stays explicit.
        .target(
            name: "PropertyLawMinimalTypes",
            dependencies: [
                "PropertyLawKit",
                .product(name: "PropertyBased", package: "swift-property-based")
            ]
        ),
        .testTarget(
            name: "PropertyLawMinimalTypesTests",
            dependencies: [
                "PropertyLawMinimalTypes",
                "PropertyLawKit",
                .product(name: "PropertyBased", package: "swift-property-based")
            ]
        ),
        .target(
            name: "PropertyLawCollections",
            dependencies: [
                "PropertyLawKit",
                .product(name: "PropertyBased", package: "swift-property-based"),
                .product(name: "DequeModule", package: "swift-collections"),
                .product(name: "OrderedCollections", package: "swift-collections"),
                .product(name: "HeapModule", package: "swift-collections"),
                .product(name: "BitCollections", package: "swift-collections"),
                .product(name: "HashTreeCollections", package: "swift-collections")
            ]
        ),
        .testTarget(
            name: "PropertyLawCollectionsTests",
            dependencies: [
                "PropertyLawCollections",
                "PropertyLawKit",
                .product(name: "PropertyBased", package: "swift-property-based"),
                .product(name: "DequeModule", package: "swift-collections"),
                .product(name: "OrderedCollections", package: "swift-collections"),
                .product(name: "HeapModule", package: "swift-collections"),
                .product(name: "BitCollections", package: "swift-collections"),
                .product(name: "HashTreeCollections", package: "swift-collections")
            ]
        ),

        // Collections/async workplan Phase 3 — async-tier-1 law coverage
        // (sync-model equivalence + clock-free order-insensitive laws) for
        // swift-async-algorithms. Same opt-in posture as
        // `PropertyLawCollections`; rides the package-scoped law builders.
        .target(
            name: "PropertyLawAsync",
            dependencies: [
                "PropertyLawKit",
                .product(name: "PropertyBased", package: "swift-property-based"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms")
            ]
        ),
        .testTarget(
            name: "PropertyLawAsyncTests",
            dependencies: [
                "PropertyLawAsync",
                "PropertyLawKit",
                .product(name: "PropertyBased", package: "swift-property-based"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms")
            ]
        ),
        // `withJobOrders` as a user has it: no `@testable`, and the one
        // dependency that a user's test target needs.
        .testTarget(
            name: "PropertyLawAsyncPublicTests",
            dependencies: ["PropertyLawAsync"]
        ),

        // The living documentation: Specs/Features run as tests, one test
        // case per scenario. See Specs/README.md.
        .testTarget(
            name: "LawSpecs",
            dependencies: [
                "PropertyLawCore",
                "PropertyLawDiscoveryTool",
                "PropertyLawKit",
                "PropertyLawAsync",
                "PropertyLawMinimalTypes",
                "PropertyLawMacroImpl",
                .product(name: "PropertyBased", package: "swift-property-based"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
                .product(name: "SwiftIfConfig", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
                .product(name: "Gherkin", package: "SwiftGherkin"),
                .product(name: "GherkinTesting", package: "SwiftGherkin")
            ],
            path: "Specs/LawSpecs"
        )
    ]
)
