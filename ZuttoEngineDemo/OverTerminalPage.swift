//
//  OverTerminalPage.swift
//  ZuttoEngineDemo
//

import SwiftUI

/// What is put over a terminal to see whether its tab stays attached: a field that
/// takes the keyboard, and a button that goes.
struct OverTerminalPage: View {
    @Environment(\.dismiss) private var dismiss

    let title: String

    @State private var text = ""

    var body: some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.headline)

            TextField("A field", text: $text)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("field over the terminal")

            Button("Done") {
                dismiss()
            }
        }
        .padding()
    }
}

#Preview {
    OverTerminalPage(title: "A sheet")
}
