/// What one of the `…ReportingOverflow` methods says when the left operand is
/// `Value.max` or `Value.min`.
///
/// There the right operand alone decides whether the result overflows. So the
/// expected answer needs only the type's comparisons. The partial value may be
/// wrong too, and the type's `magnitude` and operators may even stop the process.
internal struct OverflowFlagAtBounds<Value: FixedWidthInteger> {
    static var adding: Self {
        Self(
            method: "addingReportingOverflow(",
            call: { $0.addingReportingOverflow($1) },
            overflowsAtMax: { $0 > 0 },
            overflowsAtMin: { $0 < 0 }
        )
    }

    static var subtracting: Self {
        Self(
            method: "subtractingReportingOverflow(",
            call: { $0.subtractingReportingOverflow($1) },
            overflowsAtMax: { $0 < 0 },
            overflowsAtMin: { $0 > 0 }
        )
    }

    /// `max` is 1 in a signed type of two bits, where `max * min` fits. The -1 is
    /// never made for an unsigned type, which has no value below 0.
    static var multiplying: Self {
        Self(
            method: "multipliedReportingOverflow(by: ",
            call: { $0.multipliedReportingOverflow(by: $1) },
            overflowsAtMax: { Value.max > 1 && ($0 > 1 || ($0 < 0 && $0 != -1)) },
            overflowsAtMin: { Value.min < 0 && $0 != 0 && $0 != 1 }
        )
    }

    let method: String
    let call: (Value, Value) -> (partialValue: Value, overflow: Bool)
    let overflowsAtMax: (Value) -> Bool
    let overflowsAtMin: (Value) -> Bool

    /// Describes the first wrong answer, or returns `nil`. The generator may give
    /// no operand that overflows, so 1 and both bounds are always tried.
    func counterexample(for operand: Value) -> String? {
        let bounds = [("max", Value.max, overflowsAtMax), ("min", Value.min, overflowsAtMin)]
        for (name, bound, overflows) in bounds {
            for rhs in [operand, 1, Value.max, Value.min] {
                let expected = overflows(rhs)
                if call(bound, rhs).overflow != expected {
                    return "Self.\(name).\(method)\(rhs)).overflow = \(!expected), expected \(expected)"
                }
            }
        }
        return nil
    }
}
