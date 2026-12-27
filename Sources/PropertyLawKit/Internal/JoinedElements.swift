/// Whether taking an element out made the elements around it join, in a way that isn't a fault.
///
/// In `String` a return and a line feed become one character once nothing is between them. The elements before the
/// removed one and those after it are then fine by themselves, and only change when they are put together. In a list
/// that rearranges its elements, such as a heap, those after it change by themselves.
///
/// How many are left doesn't tell. The letters of flags can pair up anew, which gives other characters and may not
/// change how many there are.
func neighborsJoined<C: RangeReplaceableCollection>(
    in _: C.Type,
    afterRemoving removed: C.Element,
    at position: Int,
    from original: [C.Element],
    leaving left: [C.Element]
) -> Bool where C.Element: Equatable {
    let before = Array(original[..<position])
    let after = Array(original[(position + 1)...])
    return removed == original[position]
        && left != before + after
        && left == elements(ofNew: C.self, madeFrom: before + after)
        && before == elements(ofNew: C.self, madeFrom: before)
        && after == elements(ofNew: C.self, madeFrom: after)
}

/// What a new collection holds after it was given `elements`.
///
/// It is filled with `replaceSubrange`. `init(_:)` calls `insert(_:at:)` for each element unless the type has its own,
/// and a faulty `insert(_:at:)` would then agree with itself.
func elements<C: RangeReplaceableCollection>(ofNew _: C.Type, madeFrom elements: [C.Element]) -> [C.Element] {
    var collection = C()
    collection.replaceSubrange(collection.startIndex..<collection.endIndex, with: elements)
    return Array(collection)
}
