import Foundation
import Testing

/// The README's install line is what a new user copies, and nothing builds it.
/// It still said `from: "1.0.0"` when 4.15.0 was the newest release. That gives
/// 1.9.0, which has no product called `PropertyLawKit` (#207).
///
/// The rule is the same major version as the newest file in `docs/releases`,
/// and no newer than it. `from:` takes the newest version of the same major, so
/// a minor release or a fix leaves the line correct. Only a new major version
/// needs the line changed.
struct ReadmeInstallTests {

    @Test func theInstallLineGivesTheNewestRelease() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let readme = try String(contentsOf: root.appendingPathComponent("README.md"), encoding: .utf8)
        let notes = try FileManager.default.contentsOfDirectory(
            atPath: root.appendingPathComponent("docs/releases").path
        )

        let newest = try #require(Self.newestRelease(in: notes), "docs/releases has no v<version>.md")
        let installed = Self.installedVersions(in: readme)
        #expect(installed.count == 1, "README.md should have one install line")
        for version in installed {
            #expect(
                Self.gives(newest, from: version),
                "README.md says from: \(version), and the newest release note is \(newest)"
            )
        }
    }

    @Test(arguments: [
        ([4, 15, 0], true),
        ([4, 14, 0], true),
        ([4, 0, 0], true),
        ([1, 0, 0], false),
        ([3, 28, 0], false),
        ([4, 15, 1], false),
        ([5, 0, 0], false),
    ])
    func aLineMayLagWithinAMajorVersionOnly(installed: [Int], isRight: Bool) {
        #expect(Self.gives([4, 15, 0], from: installed) == isRight)
    }

    @Test func versionsAreComparedAsNumbers() {
        let notes = ["v4.9.0.md", "v4.15.0.md", "v4.9.10.md", "v3.28.0.md", "README.md", ".DS_Store"]
        #expect(Self.newestRelease(in: notes) == [4, 15, 0])
    }

    @Test func onlyThisPackagesLineIsRead() {
        let readme = """
            .package(url: "https://github.com/x-sheep/swift-property-based.git", from: "2.0.0"),
            .package(url: "https://github.com/Joseph-Cursio/SwiftPropertyLaws.git", from: "4.15.0")
            """
        #expect(Self.installedVersions(in: readme) == [[4, 15, 0]])
    }

    /// Whether SwiftPM may pick `release` for `from: installed`: the same major
    /// version, and not older.
    private static func gives(_ release: [Int], from installed: [Int]) -> Bool {
        installed.first == release.first && !release.lexicographicallyPrecedes(installed)
    }

    /// The highest version among names such as `v4.15.0.md`. As text,
    /// `v4.9.0` would come after `v4.15.0`.
    private static func newestRelease(in fileNames: [String]) -> [Int]? {
        fileNames
            .compactMap { $0.wholeMatch(of: /v(\d+\.\d+\.\d+)\.md/).map { version($0.output.1) } }
            .max { $0.lexicographicallyPrecedes($1) }
    }

    /// The version in each `.package(…)` line for this package.
    private static func installedVersions(in readme: String) -> [[Int]] {
        readme
            .matches(of: /SwiftPropertyLaws(?:\.git)?", from: "(\d+\.\d+\.\d+)"/)
            .map { version($0.output.1) }
    }

    private static func version(_ text: Substring) -> [Int] {
        text.split(separator: ".").compactMap { Int($0) }
    }
}
