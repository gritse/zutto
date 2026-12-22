//
//  ThemeControl.swift
//  Zutto
//

import SwiftUI

/// The theme: one, or with the box ticked one each for the light and the dark appearance.
struct ThemeControl: View {
    let names: [String]
    @Binding var theme: ThemeChoice

    var body: some View {
        VStack(alignment: .leading) {
            if theme.followsAppearance {
                Grid(alignment: .leading) {
                    GridRow {
                        Text("Light")
                        NamePicker(label: "Theme in the light appearance", names: names, choice: $theme.light)
                    }

                    GridRow {
                        Text("Dark")
                        NamePicker(label: "Theme in the dark appearance", names: names, choice: $theme.dark)
                    }
                }
            } else {
                NamePicker(label: "Theme", names: names, choice: $theme.both)
            }

            Toggle("Use a different theme in Dark Mode", isOn: $theme.followsAppearance)
                .disabled(!theme.canFollowAppearance)
        }
    }
}

#Preview {
    ThemeControl(names: ["Nord", "Xcode Light"], theme: .constant(ThemeChoice("light:Xcode Light,dark:Nord")))
        .padding()
}
