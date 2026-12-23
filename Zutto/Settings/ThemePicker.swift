//
//  ThemePicker.swift
//  Zutto
//

import SwiftUI

/// One theme, or none, which is the first of the list. The terminal shows each that the
/// arrow keys come to, and Escape puts back what the config said before.
struct ThemePicker: View {
    /// What VoiceOver calls it.
    let label: LocalizedStringResource

    let names: [String]
    @Binding var theme: String?

    /// The setting as the config has it, for both appearances.
    @Binding var setting: String?

    /// What it was as the list opened.
    @State private var settingBefore: String?

    private static let none = String(localized: "None")

    var body: some View {
        NamePicker(label: label, names: [Self.none] + names, chosen: theme ?? Self.none, staysOpen: true) { name in
            theme = name == Self.none ? nil : name
        } opened: {
            settingBefore = setting
        } cancelled: {
            setting = settingBefore
        }
    }
}

#Preview {
    ThemePicker(label: "Theme", names: ["Nord", "Xcode Dark"], theme: .constant("Nord"), setting: .constant("Nord"))
        .padding()
}
