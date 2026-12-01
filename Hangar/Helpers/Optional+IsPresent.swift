//
//  Optional+IsPresent.swift
//  Hangar
//

extension Optional {
    /// Whether there is a value.
    ///
    /// It lets a view turn "the thing that is shown, if any" into a `Binding<Bool>`, with
    /// `$failure.isPresent`. Setting it to `false` clears the value; setting it to `true`
    /// changes nothing, because there is no value to put there.
    var isPresent: Bool {
        get {
            self != nil
        }
        set {
            if !newValue {
                self = nil
            }
        }
    }
}
