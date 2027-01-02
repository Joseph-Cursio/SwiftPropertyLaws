import PackagePlugin

/// `swift package propertylawcheck discover --target <name>` entry point.
///
/// Walks the named target's source files and forwards them to
/// `PropertyLawDiscoveryTool`, which emits a generated test file at the
/// configured output path.
///
/// Commit 1 ships the plugin scaffold + tool invocation pipeline. The
/// CLI parsing here is intentionally minimal — enough to confirm the
/// plugin → tool argv path works. Commit 5 fleshes out the
/// target-source-file gathering and output handling.
@main
struct PropertyLawDiscoveryPlugin: CommandPlugin {

    func performCommand(context: PluginContext, arguments: [String]) async throws {
        let parsed = try ParsedArguments(arguments: arguments)

        guard parsed.subcommand == "discover" else {
            throw PluginError.unknownSubcommand(parsed.subcommand)
        }

        guard let target = parsed.target else {
            throw PluginError.missingFlag("--target")
        }

        let resolvedTarget = try context.package.targets(named: [target]).first
            ?? { throw PluginError.unknownTarget(target) }()
        let sourceFiles = sourceFilePaths(in: resolvedTarget)

        let outputPath = parsed.outputPath
            ?? defaultOutputPath(for: resolvedTarget, in: context)

        let tool = try context.tool(named: "PropertyLawDiscoveryTool")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool.path.string)
        // Dependency sources, for declarations only. Without them a type this
        // target merely *extends* is invisible — no members, no initializers,
        // not even its kind — and its diagnostic can only say so. Measured on
        // swift-syntax: `SwiftParser` had 114 such types scanned alone and 9
        // with its dependencies as context.
        process.arguments = parsed.toolArguments(
            target: target,
            moduleName: moduleName(of: resolvedTarget),
            outputPath: outputPath,
            sourceFiles: sourceFiles,
            contextFiles: dependencySourceFilePaths(of: resolvedTarget)
        )
        // What the tool writes here is passed on once it has ended. If that is
        // an error, it becomes the plugin's own, so it is printed only once.
        let errorPipe = Pipe()
        process.standardError = errorPipe
        try process.run()
        let errorOutput = errorPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let failure = PluginError(
            toolStatus: process.terminationStatus,
            crashed: process.terminationReason == .uncaughtSignal,
            errorOutput: String(decoding: errorOutput, as: UTF8.self)
        )
        if let failure, case .toolStopped = failure { throw failure }
        FileHandle.standardError.write(errorOutput)
        if let failure { throw failure }
    }

    /// Default output: `Tests/<Target>Tests/PropertyLawTests.generated.swift`.
    /// Falls back to the package root if the conventional tests dir
    /// doesn't exist; commit 5 will create the dir if missing.
    private func defaultOutputPath(for target: Target, in context: PluginContext) -> String {
        let testsDir = context.package.directory
            .appending(["Tests", "\(target.name)Tests"])
        return testsDir.appending(["PropertyLawTests.generated.swift"]).string
    }

    /// Every source file of every target this one depends on, transitively.
    ///
    /// Deduplicated and sorted: a diamond in the dependency graph would
    /// otherwise hand the same file to the scanner twice, and the tool's
    /// regeneration-as-diff guarantee needs a stable order.
    ///
    /// **This costs real time** — the scanner parses each context file. Measured
    /// on `SwiftParser` (46 target files, 102 context files): 3.1s → 17.9s.
    /// Discovery is an on-demand pass rather than a build step, so the trade is
    /// accurate diagnostics and more derivations for a slower explicit run.
    private func dependencySourceFilePaths(of target: Target) -> [String] {
        var seen: Set<String> = [target.name]
        var files: Set<String> = []

        func visit(_ dependencies: [TargetDependency]) {
            for dependency in dependencies {
                switch dependency {
                case .target(let dependencyTarget):
                    guard !isMacro(dependencyTarget), seen.insert(dependencyTarget.name).inserted else { continue }
                    files.formUnion(attributed(dependencyTarget))
                    visit(dependencyTarget.dependencies)
                case .product(let product):
                    for productTarget in product.targets {
                        guard !isMacro(productTarget), seen.insert(productTarget.name).inserted else { continue }
                        files.formUnion(attributed(productTarget))
                        visit(productTarget.dependencies)
                    }
                @unknown default:
                    continue
                }
            }
        }
        visit(target.dependencies)
        return files.sorted()
    }

    /// A macro's implementation runs in the compiler. Nothing can import it, nor
    /// what only it depends on, such as swift-syntax.
    private func isMacro(_ target: Target) -> Bool {
        (target as? SourceModuleTarget)?.kind == .macro
    }

    /// `Module=path` entries, so the tool can tell the emitter which module to
    /// `import` for a type this target only extends. A bare path would leave
    /// the emitter naming a foreign type it never imported — the same defect
    /// the `@testable import <Target>` line was added to fix, one module over.
    private func attributed(_ target: Target) -> [String] {
        sourceFilePaths(in: target).map { "\(moduleName(of: target))=\($0)" }
    }

    /// The name to `import` the target by. SwiftPM turns what Swift doesn't
    /// allow in one into `_`, so a target `my-lib` is the module `my_lib`.
    private func moduleName(of target: Target) -> String {
        (target as? SourceModuleTarget)?.moduleName ?? target.name
    }

    private func sourceFilePaths(in target: Target) -> [String] {
        guard let sourceModuleTarget = target as? SourceModuleTarget else { return [] }
        return sourceModuleTarget.sourceFiles
            .filter { $0.path.extension == "swift" }
            .map { $0.path.string }
            .sorted()
    }
}

import Foundation
