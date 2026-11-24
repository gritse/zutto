//
//  RenamePopover.swift
//  Hangar
//

import SwiftUI

/// The content of a popover for renaming something: one text field that takes the keyboard.
/// Return keeps the name and closes the popover. Escape, or a click outside, closes it
/// without changing anything.
struct RenamePopover: View {
    /// Shown while the field is empty.
    let placeholder: String

    let commit: (String) -> Void

    @State private var text: String

    @FocusState private var isFocused: Bool

    @Environment(\.dismiss) private var dismiss

    init(text: String, placeholder: String, commit: @escaping (String) -> Void) {
        self.placeholder = placeholder
        self.commit = commit
        self.text = text
    }

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.roundedBorder)
            .frame(width: 220)
            .focused($isFocused)
            .onSubmit {
                commit(text)
                dismiss()
            }
            .onExitCommand {
                dismiss()
            }
            .onAppear {
                isFocused = true
            }
            .padding(12)
    }
}

#Preview {
    RenamePopover(text: "Build server", placeholder: "Workspace 1", commit: { _ in })
}
