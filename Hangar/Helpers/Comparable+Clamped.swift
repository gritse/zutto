//
//  Comparable+Clamped.swift
//  Hangar
//

nonisolated extension Comparable {
    /// The value, or the nearest end of the range when it lies outside.
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
