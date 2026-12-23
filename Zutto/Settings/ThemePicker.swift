//
//  ThemePicker.swift
//  Zutto
//

import SwiftUI

/// One theme, or none, which is the first of the list. The terminal shows each that the
/// arrow keys come to.
struct ThemePicker: View {
    /// What VoiceOver calls it.
    let label: LocalizedStringResource

    let names: [String]
    @Binding var theme: String?

    private static let none = String(localized: "None")

    var body: some View {
        NamePicker(label: label, names: [Self.none] + names, chosen: theme ?? Self.none, staysOpen: true) { name in
            theme = name == Self.none ? nil : name
        }
    }
}

#Preview {
    ThemePicker(label: "Theme", names: ["Nord", "Xcode Dark"], theme: .constant("Nord"))
        .padding()
}
