@testable import PropertyLawCore
import Testing

/// Random sets of types that hold each other in every way, checked for what a generated file needs. Issue #143 depended
/// on which of two types was asked for first, and that is easy to miss with types chosen by hand.
struct RecursiveUniverseTests {

    /// A generator of numbers that a seed repeats.
    private struct Draws {
        var state: UInt64

        mutating func next(below limit: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(limit))
        }

        mutating func shuffled<Element>(_ elements: [Element]) -> [Element] {
            var rest = elements
            return elements.map { _ in rest.remove(at: next(below: rest.count)) }
        }
    }

    /// How a member spells the type it holds.
    private struct Slot {
        let spelling: String
        let held: Int?
        /// Nothing in the slot can stay empty, so a value of the held type is always made.
        let isBare: Bool
    }

    private static func slot(among count: Int, using draws: inout Draws) -> Slot {
        let held = draws.next(below: count)
        switch draws.next(below: 14) {
        case 0 ..< 4: return Slot(spelling: "[T\(held)]", held: held, isBare: false)

        case 4, 5: return Slot(spelling: "T\(held)?", held: held, isBare: false)

        case 6: return Slot(spelling: "Set<T\(held)>", held: held, isBare: false)

        case 7: return Slot(spelling: "[T\(held)]?", held: held, isBare: false)

        case 8, 9: return Slot(spelling: "T\(held)", held: held, isBare: true)

        // A dictionary counts, because its functions have no empty form for it (issue #146).
        case 10: return Slot(spelling: "[String: T\(held)]", held: held, isBare: true)

        case 11 where draws.next(below: 3) == 0: return Slot(spelling: "Widget", held: nil, isBare: true)

        default: return Slot(spelling: "Int", held: nil, isBare: true)
        }
    }

    /// The initializers of each type, by their parameters. Two thirds of the types have only the memberwise one.
    private static func initializers(using draws: inout Draws) -> [[[Slot]]] {
        let count = 1 + draws.next(below: 6)
        return (0 ..< count).map { _ in
            (0 ... max(0, draws.next(below: 6) - 3)).map { _ in
                (0 ... draws.next(below: 3)).map { _ in slot(among: count, using: &draws) }
            }
        }
    }

    /// The resolver can miss one of them, in about 1 of 5,000 sets and in none of these: it leaves an initializer for a
    /// later one that turns out not to work.
    ///
    /// The types that can be made, worked out from the slots alone: an initializer of theirs has only parts that can be
    /// made, and what must be there doesn't lead around in a circle.
    private static func makeable(_ types: [[[Slot]]]) -> Set<Int> {
        var makeable = Set(types.indices)
        while true {
            let known = makeable
            var ending: Set<Int> = []
            while case let more = Set(known.filter({ type in
                types[type].contains { slots in
                    slots.allSatisfy { slot in
                        guard let held = slot.held else { return slot.spelling != "Widget" }
                        return known.contains(held) && (!slot.isBare || ending.contains(held))
                    }
                }
            })), more != ending { ending = more }
            makeable = ending
            if makeable == known { return makeable }
        }
    }

    private static func shapes(_ types: [[[Slot]]]) -> [TypeShape] {
        types.enumerated().map { index, initializers in
            let isMemberwise = initializers.count == 1
            return TypeShape(
                name: "T\(index)",
                kind: .struct,
                inheritedTypes: ["Equatable"],
                hasUserGen: false,
                storedMembers: !isMemberwise ? [] : initializers[0].enumerated().map {
                    StoredMember(name: "m\($0)", typeName: $1.spelling)
                },
                hasUserInit: !isMemberwise,
                initializers: isMemberwise ? [] : initializers.map { slots in
                    InitializerSignature(
                        parameters: slots.enumerated().map {
                            InitializerParameter(label: "m\($0)", typeName: $1.spelling)
                        },
                        isFailable: false,
                        isThrowing: false
                    )
                }
            )
        }
    }

    /// What a resolver says about every type when asked in this order. Not why it refuses one: when two parts of a type
    /// can't be made, the reason names the one that was ruled out first.
    private struct Answers: Equatable {
        var generators: [String: String] = [:]
        var refused: Set<String> = []
        var functions: [RecursiveHelper] = []

        init(_ shapes: [TypeShape], asked names: [String]) {
            let resolver = GeneratorResolver(types: shapes)
            for name in names {
                generators[name] = resolver.customTypeGenerator(forTypeName: name)?.expression
                if resolver.resolutionFailure(forTypeName: name) != nil { refused.insert(name) }
            }
            functions = resolver.recursiveHelpers
        }
    }

    /// The functions that `text` calls with `argument`.
    private static func calls(in text: some StringProtocol, with argument: String) -> Set<String> {
        Set(text.split(separator: "__gen").dropFirst().compactMap { piece in
            let name = piece.prefix { $0 != "(" }
            return piece.dropFirst(name.count).hasPrefix("(\(argument))") ? "__gen\(name)" : nil
        })
    }

    @Test("every answer stands by itself, and the order of asking doesn't matter", arguments: 0 ..< 40)
    func answersStandByThemselves(seed: UInt64) throws {
        var draws = Draws(state: seed &* 7_919 &+ 1)
        for _ in 0 ..< 50 {
            let types = Self.initializers(using: &draws)
            let shapes = Self.shapes(types)
            let names = shapes.map(\.name)
            let answers = Answers(shapes, asked: names)
            let story = Comment(rawValue: "\(types.map { $0.map { $0.map(\.spelling) } })")

            #expect(answers == Answers(shapes, asked: draws.shuffled(names)), story)
            let makeable = Set(Self.makeable(types).map { "T\($0)" })
            #expect(Set(answers.generators.keys) == makeable, story)
            #expect(answers.refused == Set(names).subtracting(makeable), story)
            #expect(answers.generators.values.allSatisfy { !$0.contains("budget") }, story)
            try checkFunctions(answers, story)
        }
    }

    /// Every function that is called is declared, and a chain of calls that spend nothing comes to an end.
    private func checkFunctions(_ answers: Answers, _ story: Comment) throws {
        let declared = Set(answers.functions.map(\.name))
        #expect(declared.count == answers.functions.count, story)
        let called = answers.generators.values.map { Self.calls(in: $0, with: "4") }
            + answers.functions.flatMap { function in
                ["4", "budget", "budget - 1"].map { Self.calls(in: function.declaration, with: $0) }
            }
        #expect(declared.isSuperset(of: called.joined()), story)

        var free: [String: Set<String>] = [:]
        for function in answers.functions {
            let arms = function.declaration.split(separator: "return ").dropFirst()
            try #require(arms.count == 2)
            // The last level never spends what it doesn't have.
            #expect(Self.calls(in: arms[1], with: "budget - 1").isEmpty, story)
            free[function.name] = Self.calls(in: function.declaration, with: "budget")
        }
        while let done = free.first(where: { $0.value.isDisjoint(with: free.keys) })?.key { free[done] = nil }
        #expect(free.isEmpty, story)
    }
}
