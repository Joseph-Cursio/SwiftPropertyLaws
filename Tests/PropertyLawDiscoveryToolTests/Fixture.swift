import Foundation

/// A temporary directory of Swift sources, removed by `remove()`.
struct Fixture {
    let directory: String
    let sourcePaths: [String]

    init(files: [String: String]) throws {
        directory = NSTemporaryDirectory().appending("PropertyLawRun-\(UUID().uuidString)/")
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        var paths: [String] = []
        for (name, contents) in files.sorted(by: { $0.key < $1.key }) {
            let path = directory + name
            try contents.write(toFile: path, atomically: true, encoding: .utf8)
            paths.append(path)
        }
        sourcePaths = paths
    }

    func path(_ relative: String) -> String {
        directory + relative
    }

    /// Writes a file into the directory without making it one of the
    /// sources, as a dependency's source passed with `--context-files` is.
    func write(_ name: String, _ contents: String) throws -> String {
        let path = directory + name
        try contents.write(toFile: path, atomically: true, encoding: .utf8)
        return path
    }

    /// The tool's arguments for these sources, with `extra` flags before
    /// `--source-files`.
    func arguments(output: String, _ extra: [String] = []) -> [String] {
        ["--target", "Module", "--output", output] + extra + ["--source-files"] + sourcePaths
    }

    func remove() {
        try? FileManager.default.removeItem(atPath: directory)
    }
}
