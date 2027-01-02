extension Array {
    /// The elements that `isBetter` accepts, or all if it accepts none.
    func preferring(_ isBetter: (Element) -> Bool) -> Self {
        let better = filter(isBetter)
        return better.isEmpty ? self : better
    }
}
