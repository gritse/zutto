//
//  MessageField.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A field for a message, which is sent as one paste and then Return. A message that
/// was refused stays in the field.
struct MessageField: View {
    let terminal: TabTerminal

    @State private var message = ""

    var body: some View {
        HStack {
            TextField("A message", text: $message)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("message")

            Button("Send") {
                if terminal.send(message) {
                    message = ""
                }
            }
        }
        .padding(8)
    }
}
