import Foundation
@testable import PropertyLawDiscoveryTool
import Testing

/// The scaffold file collects `gen()` stubs only for partially-derivable
/// `.todo` types — fully-derivable types (auto-test file) and non-scaffoldable
/// ones (classes / external) are excluded.
struct ScaffoldFileEmitterTests {

    @Test func emitsStubsOnlyForPartiallyDerivableTypes() throws {
        let dir = try makeFixtureDir([
            "Models.swift": """
                struct Doc: Equatable {        // partial: url has no generator
                    let id: Int
                    let widget: Widget
                }
                struct Point: Equatable {       // fully derivable → no scaffold
                    let x: Int
                    let y: Int
                }
                final class Box: Equatable {    // class → not scaffoldable
                    let value: Int
                    init(value: Int) { self.value = value }
                    static func == (l: Box, r: Box) -> Bool { l.value == r.value }
                }
                """,
        ])
        defer { try? FileManager.default.removeItem(atPath: dir) }

        let map = ModuleScanner.scan(sourceFiles: filePaths(in: dir))
        let scaffold = try #require(ScaffoldFileEmitter.emit(map: map))

        #expect(scaffold.contains("extension Doc {"))
        #expect(scaffold.contains("<#Generator<Widget>#>"))
        #expect(scaffold.contains("Doc(id: $0.0, widget: $0.1)"))
        #expect(scaffold.contains("import PropertyLawKit"))
        // Fully-derivable and class types are not scaffolded.
        #expect(scaffold.contains("extension Point") == false)
        #expect(scaffold.contains("extension Box") == false)
        #expect(scaffold.contains("1 type(s) partially derived"))
    }

    /// The scaffold becomes the type's own `gen()`, so its integers are bounded like a derived one's.
    /// `Total` adds only by an extension, and `Part` only as a part of it.
    @Test func boundsTheIntegersOfATypeThatAdds() throws {
        let dir = try makeFixtureDir([
            "Models.swift": """
                struct Part: Equatable { let size: Int }
                struct Total: Equatable { let count: Int; let part: Part; let widget: Widget }
                struct Label: Equatable { let count: Int; let part: Part; let widget: Widget }
                """,
            "Total+Monoid.swift": "extension Total: Monoid {}",
        ])
        defer { try? FileManager.default.removeItem(atPath: dir) }

        let map = ModuleScanner.scan(sourceFiles: filePaths(in: dir))
        let scaffold = try #require(ScaffoldFileEmitter.emit(map: map))

        #expect(scaffold.contains("""
            zip(Gen<Int>.boundedForArithmetic(), Gen<Int>.boundedForArithmetic().map { Part(size: $0) }, \
            <#Generator<Widget>#>)
            """))
        #expect(scaffold.contains("zip(Gen<Int>.int(), Gen<Int>.int().map { Part(size: $0) }, <#Generator<Widget>#>)"))
    }

    /// A slot typed with a bare nested name is filled, not left as a hole: the
    /// stub's members are read from inside the type that declares them.
    @Test func fillsANestedMemberFromTheTypesOwnScope() throws {
        let dir = try makeFixtureDir([
            "Models.swift": """
                struct Doc: Equatable {
                    struct Meta: Equatable { let n: Int }
                    let meta: Meta
                    let widget: Widget
                }
                """,
        ])
        defer { try? FileManager.default.removeItem(atPath: dir) }

        let map = ModuleScanner.scan(sourceFiles: filePaths(in: dir))
        let scaffold = try #require(ScaffoldFileEmitter.emit(map: map))

        #expect(scaffold.contains("Doc.Meta(n: $0)"))
        #expect(scaffold.contains("<#Generator<Meta>#>") == false)
        #expect(scaffold.contains("<#Generator<Widget>#>"))
    }

    @Test func returnsNilWhenNothingScaffoldable() throws {
        let dir = try makeFixtureDir([
            "Plain.swift": """
                struct Point: Equatable { let x: Int; let y: Int }
                """,
        ])
        defer { try? FileManager.default.removeItem(atPath: dir) }

        let map = ModuleScanner.scan(sourceFiles: filePaths(in: dir))
        #expect(ScaffoldFileEmitter.emit(map: map) == nil)
    }

    private func makeFixtureDir(_ files: [String: String]) throws -> String {
        let dir = NSTemporaryDirectory().appending("PropertyLawScaffold-\(UUID().uuidString)/")
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for (name, contents) in files {
            try contents.write(toFile: dir + name, atomically: true, encoding: .utf8)
        }
        return dir
    }

    private func filePaths(in dir: String) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: dir).map { dir + $0 }) ?? []
    }
}
