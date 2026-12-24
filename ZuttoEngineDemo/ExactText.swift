//
//  ExactText.swift
//  ZuttoEngineDemo
//

import SwiftUI

/// A text a person compares letter by letter with what a machine prints, such as a
/// fingerprint, a key's line or a command: shown exactly as it is, in a font of one
/// width.
///
/// SwiftUI breaks a word that is longer than its line with a hyphen, which would be a
/// character more than the text has. A zero-width space between the characters lets a
/// line end between any two of them without one. Those spaces are only in what is
/// drawn: what is read out, and what a test reads, is the text itself, and it is
/// copied by a button, not by selecting it, which would take the spaces along.
struct ExactText: View {
    let text: String

    var body: some View {
        Text(verbatim: text.map(String.init).joined(separator: "\u{200B}"))
            .font(.footnote.monospaced())
            .accessibilityLabel(Text(verbatim: text))
    }
}
