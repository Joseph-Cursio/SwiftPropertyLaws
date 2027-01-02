import Testing

/// What the rest of the source says about a property that is written without its type (issue #138). The macro sees one
/// declaration, so only discovery can use this.
struct UntypedPropertyTests {
    private let unknown = "property `x` is written without its type"

    private func generator(_ property: String, beside source: String) -> String {
        ScannedPackage.scan(target: [source + "\nstruct Order: Equatable { \(property) }"]).generator(of: "Order")
    }

    // MARK: - A property wrapper

    @Test(arguments: [
        "@Money var x = 9.99", "@Money var x = 3", "@available(macOS 15, *) @Money var x = 3",
    ])
    func theWrapperChoosesTheType(property: String) {
        let wrapper = "@propertyWrapper struct Money: Equatable { let id = 1; var wrappedValue: Float }"
        #expect(generator(property, beside: wrapper)
            == "Gen<Float>.float(in: -1_000_000...1_000_000).map { Order(x: $0) }")
    }

    /// `Value` is whatever the value makes it.
    @Test func aGenericWrapperLeavesTheTypeToTheValue() {
        let wrapper = "@propertyWrapper struct Clamped<Value: Equatable>: Equatable { var wrappedValue: Value }"
        #expect(generator("@Clamped var x = true", beside: wrapper) == "Gen<Bool>.bool().map { Order(x: $0) }")
        #expect(generator("@Clamped var x = 3", beside: wrapper) == "Gen<Int>.int().map { Order(x: $0) }")
        // The argument says what it is, and nothing here reads that.
        #expect(generator("@Clamped<Float> var x = 0.5", beside: wrapper).contains(unknown))
    }

    private let money = "Gen<Float>.float(in: -1_000_000...1_000_000).map { Order(x: $0) }"

    /// The parameter has nothing to do with the value.
    @Test(arguments: ["@Length<Int> var x = 1.5", "@Length var x = 1.5"])
    func aGenericWrapperMayHaveATypeOfItsOwn(property: String) {
        let wrapper = "@propertyWrapper struct Length<U: Equatable>: Equatable { var wrappedValue: Float }"
        #expect(generator(property, beside: wrapper) == money)
    }

    @Test(arguments: [
        ("var wrappedValue = Float(1)", true), ("var wrappedValue = makeValue()", false),
        ("#if DEBUG\nvar wrappedValue: Float\n#endif\n", false),
    ])
    func aWrapperWhoseTypeIsNotWrittenIsReadFromItsValue(body: String, isShown: Bool) {
        let found = generator("@Money var x = 0.5", beside: "@propertyWrapper struct Money: Equatable { \(body) }")
        #expect(isShown ? found == money : found.contains(unknown))
    }

    @Test func aListOfTheParameterIsNotTheValuesType() {
        let wrapper = "@propertyWrapper struct Kept<Value: Equatable>: Equatable { var wrappedValue: Value? }"
        #expect(generator("@Kept var x = true", beside: wrapper).contains(unknown))
    }

    /// `Logged` wraps `Money`, and the initializer takes what `Money` wraps.
    @Test func theInnermostWrapperChoosesTheType() {
        let wrappers = "@propertyWrapper struct Logged<Value: Equatable>: Equatable { var wrappedValue: Value }\n"
            + "@propertyWrapper struct Money: Equatable { var wrappedValue: Float }"
        #expect(generator("@Logged @Money var x = 1.5", beside: wrappers) == money)
    }

    /// `Kind` in the wrapper isn't the one in `Order`.
    @Test func theWrappersTypeIsReadInTheWrapper() {
        let wrapper = "@propertyWrapper struct Level { enum Kind { case low }; var wrappedValue: Kind }"
        let inside = generator("enum Kind { case other }; @Level var x = .low", beside: wrapper)
        #expect(inside.contains("Level.Kind.low"))
    }

    /// `Price` in Shop's wrapper is Shop's, and no name for it is left.
    @Test func aWrappersTypeThatMeansAnotherOneIsNotUsed() {
        let map = ScannedPackage.scan(
            target: "struct Price { let cents: Int }\nstruct Order: Equatable { @Fee var x = makeFee() }",
            library: "public struct Price { public init(a: Int) {} }\n"
                + "@propertyWrapper public struct Fee { public var wrappedValue: Price }"
        )
        #expect(map.generator(of: "Order").contains(unknown))
    }

    @Test func aDependencysWrapperCounts() {
        let map = ScannedPackage.scan(
            target: "struct Order: Equatable { @Money var x = 9.99 }",
            library: "@propertyWrapper public struct Money { public var wrappedValue: Float }"
        )
        #expect(map.generator(of: "Order") == "Gen<Float>.float(in: -1_000_000...1_000_000).map { Order(x: $0) }")
    }

    // MARK: - The case of an enum

    @Test(arguments: [
        "enum Status { case open, closed }",
        "enum Status { case closed }\nextension Status { static let closing = Status.closed }\n",
    ])
    func aCaseShowsTheType(source: String) {
        let property = source.contains("open") ? "var x = Status.open" : "var x = Status.closed"
        #expect(generator(property, beside: source).contains("Status.closed"))
    }

    @Test(arguments: [
        ("enum Method { case GET }", "Method.GET", "Method.GET"),
        ("enum Method { case get }\ntypealias Verb = Method", "Verb.get", "Method.get"),
        ("enum Shape { case circle(radius: Int) }", "Shape.circle(radius: 1)", "Shape.circle(radius: $0)"),
        ("enum Codec { case H264(level: Int) }", "Codec.H264(level: 1)", "Codec.H264(level: $0)"),
    ])
    func otherSpellingsOfACaseShowItToo(source: String, value: String, made: String) {
        #expect(generator("var x = \(value)", beside: source).contains(made))
    }

    @Test func aTypeInsideSelfIsFound() {
        #expect(generator("enum Kind: Hashable { case low }; var x = Set<Self.Kind>()", beside: "")
            .contains("Order.Kind.low"))
    }

    @Test(arguments: [
        ("enum Status { case open; static let limit = 3 }", "Status.limit"),
        ("enum Status { case open(Int) }", "Status.open"),
        ("enum Status<T> { case open }", "Status.open"),
        ("enum Status { case open }", "Status.open(3)"),
        ("typealias Status = Other\ntypealias Other = Status", "Status.open"),
        ("struct Status { let a: Int; static let open = 3 }", "Status.open"),
        ("", "Status.open"),
    ])
    func anythingElseIsNotGuessed(source: String, value: String) {
        #expect(generator("var x = \(value)", beside: source).contains(unknown))
    }

    // MARK: - A generic type

    @Test(arguments: ["Box(item: 3)", "Box()"])
    func aCallOfAGenericTypeDoesNotSayWhatItHolds(value: String) {
        let box = "struct Box<Item: Equatable>: Equatable { var item: Item }\n"
            + "extension Box where Item == Int { static func gen() -> Int { 1 } }"
        #expect(generator("var x = \(value)", beside: box).contains(unknown))
    }

    @Test func aBareNameOfAGenericTypeIsNotUsed() {
        let map = ScannedPackage.scan(target: [
            "struct Box<Item> { static func gen() -> Int { 1 } }\nstruct Order: Equatable { let x: [Box] }",
        ])
        #expect(map.generator(of: "Order").contains("`Box`, inside `[Box]`, is not"))
    }
}
