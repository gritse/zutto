//
//  ExactText.swift
//  Zutto
//

import SwiftUI

/// A text the person compares letter by letter with what a machine prints, as a
/// fingerprint, or types there: shown exactly as it is, in a font of one width.
///
/// SwiftUI breaks a word that is longer than its line with a hyphen, which would be a
/// character more than the text has. A zero-width space between the characters lets a
/// line end anywhere without one. Those spaces are only drawn: what is read out is the
/// text itself, and it is copied with a button.
struct ExactText: View {
    let text: String

    var body: some View {
        Text(verbatim: text.map(String.init).joined(separator: "\u{200B}"))
            .font(.footnote.monospaced())
            .accessibilityLabel(Text(verbatim: text))
    }
}

#Preview {
    ExactText(text: "SHA256:uNiVztksCsDhcc0u9e8BgrJXVGDzHhLJfDNSiqkSVbA")
        .padding()
}
