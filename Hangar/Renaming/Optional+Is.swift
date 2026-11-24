//
//  Optional+Is.swift
//  Hangar
//

extension Optional where Wrapped: Equatable {
    /// Whether the value is `candidate`.
    ///
    /// It lets a view turn "which item is being renamed" into a `Binding<Bool>` for one
    /// item, with `$renaming[is: item.id]`. Setting it to `true` picks the candidate;
    /// setting it to `false` clears the value, but only if it still is the candidate.
    subscript(is candidate: Wrapped) -> Bool {
        get {
            self == candidate
        }
        set {
            if newValue {
                self = candidate
            } else if self == candidate {
                self = nil
            }
        }
    }
}
