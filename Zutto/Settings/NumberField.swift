//
//  NumberField.swift
//  Zutto
//

import SwiftUI

/// A field for a number, which counts once it was typed: with Return, or by leaving the
/// field, its tab or the window. What cannot be read as one is dropped, and the field shows the number there is.
struct NumberField: View {
    /// What VoiceOver calls it.
    let label: LocalizedStringResource
    @Binding var number: Double

    @State private var typed = TypedNumber(0)
    @FocusState private var isFocused: Bool

    /// Changes when the row is reset, which drops what was typed.
    @Environment(\.settingResets) private var resets

    var body: some View {
        TextField(text: $typed.text) {
            Text(label)
        }
        .labelsHidden()
        .frame(width: 56)
        .focused($isFocused)
        .onSubmit(end)
        .onChange(of: isFocused) {
            if !isFocused {
                end()
            }
        }
        // The field goes without losing its focus first, as its tab or its window does.
        .onDisappear(perform: end)
        .onChange(of: resets) {
            typed = TypedNumber(number)
        }
        .onChange(of: number, initial: true) {
            typed.follow(number)
        }
    }

    private func end() {
        if let new = typed.typed {
            number = new
        }

        // Also when the number was refused, or brought within what the setting takes.
        typed = TypedNumber(number)
    }
}

#Preview {
    @Previewable @State var number = 13.0

    NumberField(label: "Size", number: $number)
        .padding()
}
