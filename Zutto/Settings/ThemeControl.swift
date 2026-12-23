//
//  ThemeControl.swift
//  Zutto
//

import SwiftUI

/// The theme: one, or with the box ticked one each for the light and the dark appearance.
struct ThemeControl: View {
    let names: [String]
    @Binding var theme: ThemeChoice

    /// The setting as the config has it, which Escape in a list puts back.
    @Binding var setting: String?

    var body: some View {
        VStack(alignment: .leading) {
            if theme.followsAppearance {
                Grid(alignment: .leading) {
                    GridRow {
                        Text("Light")
                        ThemePicker(label: "Theme in the light appearance", names: names, theme: $theme.light, setting: $setting)
                    }

                    GridRow {
                        Text("Dark")
                        ThemePicker(label: "Theme in the dark appearance", names: names, theme: $theme.dark, setting: $setting)
                    }
                }
            } else {
                ThemePicker(label: "Theme", names: names, theme: $theme.both, setting: $setting)
            }

            Toggle("Use a different theme in Dark Mode", isOn: $theme.followsAppearance)
                .disabled(!theme.canFollowAppearance)
        }
    }
}

#Preview {
    ThemeControl(names: ["Nord", "Xcode Light"], theme: .constant(ThemeChoice("light:Xcode Light,dark:Nord")), setting: .constant(nil))
        .padding()
}
