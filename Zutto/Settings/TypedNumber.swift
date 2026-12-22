//
//  TypedNumber.swift
//  Zutto
//

/// The text of a number field, and the number it stands for until the person types
/// another one. A field that is only passed through, with the keyboard or the pointer,
/// gives nothing, so that it never writes a number that is old by then.
nonisolated struct TypedNumber: Equatable, Sendable {
    /// What the field reads, which the person changes.
    var text: String

    /// The number the text was made from.
    private let shown: Double

    init(_ number: Double) {
        shown = number
        text = ConfigNumber.shown(number)
    }

    /// The number the person typed, or `nil` for none: the text is as it was, or is no
    /// number.
    var typed: Double? {
        isUntouched ? nil : ConfigNumber.read(text)
    }

    /// The setting has another number. What the person is typing stays.
    mutating func follow(_ number: Double) {
        if isUntouched {
            self = TypedNumber(number)
        }
    }

    private var isUntouched: Bool {
        text == ConfigNumber.shown(shown)
    }
}
