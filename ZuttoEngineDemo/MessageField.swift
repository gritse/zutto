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

    @State private var message: String

    /// - Parameter message: What stands in the field at first.
    init(terminal: TabTerminal, message: String = "") {
        self.terminal = terminal
        _message = State(initialValue: message)
    }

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
