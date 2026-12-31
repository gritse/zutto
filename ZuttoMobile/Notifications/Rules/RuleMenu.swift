//
//  RuleMenu.swift
//  Zutto
//

#if DEBUG

import SwiftUI

/// What is chosen for a rule, and the choices behind it. Its text is the app's own, not that of a
/// picker's menu: that one begins further in than the name above it, and takes two lines in the
/// room of one where the text is large.
struct RuleMenu<Choice: Hashable, Choices: View>: View {
    @Binding var choice: Choice
    let text: Text
    @ViewBuilder let choices: Choices

    var body: some View {
        Menu {
            Picker("Choices", selection: $choice) { choices }
                .pickerStyle(.inline)
                .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                text.multilineTextAlignment(.leading)

                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, RuleRowRoom.height)
            .contentShape(.rect)
        }
        .padding(.vertical, -RuleRowRoom.height)
    }
}

#endif
