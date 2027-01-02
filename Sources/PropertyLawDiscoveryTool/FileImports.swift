import PropertyLawSyntaxSupport
import SwiftSyntax

/// What a file imports, also inside `#if`.
struct FileImports {
    /// The modules that it imports whole.
    var modules: Set<String> = []
    /// The names that it imports one by one, each with its modules: `import
    /// struct Shop.Price` shows the file nothing else of Shop.
    var names: [String: Set<String>] = [:]
    /// The modules that it passes on to whoever imports its own.
    var exported: Set<String> = []
    /// The names that it passes on one by one, as `names` has them.
    var exportedNames: [String: Set<String>] = [:]

    init(_ tree: SourceFileSyntax) {
        for item in TopLevelName.statements(in: tree.statements) {
            guard let found = item.as(ImportDeclSyntax.self), let first = found.path.first else { continue }
            let module = ConformanceInspector.name(of: first.name)
            let isExported = found.attributes.trimmedDescription.contains("@_exported")
            if found.importKindSpecifier != nil, let last = found.path.last, found.path.count > 1 {
                let name = ConformanceInspector.name(of: last.name)
                names[name, default: []].insert(module)
                if isExported { exportedNames[name, default: []].insert(module) }
            } else {
                modules.insert(module)
                if isExported { exported.insert(module) }
            }
        }
    }
}
