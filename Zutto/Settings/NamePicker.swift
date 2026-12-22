//
//  NamePicker.swift
//  Zutto
//

import SwiftUI

/// A button that shows the name chosen, and opens a list to choose another one from.
/// The list stays open, so that one name after another can be tried.
struct NamePicker: View {
    /// What VoiceOver calls it.
    let label: LocalizedStringResource
    let names: [String]
    @Binding var choice: String?

    @State private var isOpen = false

    var body: some View {
        Button {
            isOpen = true
        } label: {
            // As wide for every name, so that the list beside it stays where it is.
            Text(choice ?? String(localized: "None"))
                .lineLimit(1)
                .frame(width: 200, alignment: .leading)
        }
        .accessibilityLabel(Text(label))
        .accessibilityValue(choice ?? String(localized: "None"))
        .popover(isPresented: $isOpen, arrowEdge: .trailing) {
            NameList(names: names, choice: $choice)
        }
    }
}

#Preview {
    NamePicker(label: "Theme", names: ["Nord", "Xcode Dark"], choice: .constant("Nord"))
        .padding()
}
