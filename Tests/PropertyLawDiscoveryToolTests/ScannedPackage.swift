import Foundation
import PropertyLawCore
@testable import PropertyLawDiscoveryTool

/// A target and the modules it depends on, scanned from files on disk.
enum ScannedPackage {
    static func scan(
        target: [String],
        modules: [String: String] = [:],
        suppressions: Set<String> = []
    ) -> ConformanceMap {
        let folder = NSTemporaryDirectory().appending("ScannedPackage-\(UUID().uuidString)/")
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: folder) }
        func write(_ source: String, _ name: String) -> String {
            let path = "\(folder)\(name).swift"
            try? source.write(toFile: path, atomically: true, encoding: .utf8)
            return path
        }
        return ModuleScanner.scan(
            sourceFiles: target.enumerated().map { write($0.element, "Target\($0.offset)") },
            contextFiles: modules.map { "\($0.key)=\(write($0.value, $0.key))" },
            module: "Demo",
            suppressions: suppressions
        )
    }

    /// One file, which imports the one module it depends on, `Library`.
    static func scan(target: String, library: String) -> ConformanceMap {
        scan(target: ["import Library\n" + target], modules: ["Library": library])
    }
}

extension ConformanceMap {
    /// The generated file, without the lines in front of the tests.
    func imports(suppressions: Set<String> = []) -> [String] {
        GeneratedFileEmitter.emit(target: "Demo", map: self, suppressions: suppressions)
            .split(separator: "\n")
            .filter { $0.hasPrefix("import ") || $0.hasPrefix("@testable import ") }
            .map(String.init)
            .filter { !["import Testing", "import PropertyLawKit", "@testable import Demo"].contains($0) }
    }

    /// The generator that the type's tests are given, or why it has none.
    func generator(of typeName: String) -> String {
        guard let entry = entries.first(where: { $0.typeName == typeName }) else { return "no entry" }
        if case .todo(let reason) = entry.derivationStrategy { return reason }
        return GeneratorExpressionEmitter.expression(typeName: typeName, strategy: entry.derivationStrategy)
    }
}
