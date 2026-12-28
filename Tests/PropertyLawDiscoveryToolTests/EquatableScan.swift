import PropertyLawCore
@testable import PropertyLawDiscoveryTool
import Testing

/// `Equatable`, the protocols of the standard library, Foundation and the kit
/// that refine it, and `NSObject`, for a class that inherits from it. The
/// system's were read from the macOS SDK's `.swiftinterface` files.
let namesWithEquatable: Set<String> = [
    "Equatable",
    "AdditiveArithmetic", "BinaryFloatingPoint", "BinaryInteger", "Comparable", "DurationProtocol",
    "FixedWidthInteger", "FloatingPoint", "Hashable", "InstantProtocol", "Numeric", "OptionSet", "SIMD",
    "SetAlgebra", "SignedInteger", "SignedNumeric", "Strideable", "StringProtocol", "UnsignedInteger",
    "AttributedStringProtocol", "DiscreteFormatStyle", "FormatStyle", "NSObject", "ParseStrategy",
    "ParseableFormatStyle", "ReferenceConvertible", "SortComparator",
    "DefensiveCopy", "StableIdentity", "ValueSemantic",
]

/// Scans `source` as the target's only file, and `context` as one of a
/// dependency called `Core`.
func scan(_ source: String, context: String? = nil) throws -> ConformanceMap {
    let fixture = try Fixture(files: ["Module.swift": source])
    defer { fixture.remove() }
    let contextFiles = try context.map { ["Core=" + (try fixture.write("Core.swift", $0))] } ?? []
    return ModuleScanner.scan(sourceFiles: fixture.sourcePaths, contextFiles: contextFiles)
}

func checks(of name: String, in map: ConformanceMap) throws -> Set<KnownProtocol> {
    try #require(map.entries.first { $0.typeName == name }).conformances
}
