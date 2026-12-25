//
//  ProgramNameField.swift
//  Zutto
//

import SwiftUI

/// What the popover of the list of programs shows: a field for a program's name, which
/// has the keyboard as it comes up, one line under it that says what is wrong with what
/// was typed, and Cancel and Add. The line has its room also while it says nothing, so
/// that the popover keeps its size.
struct ProgramNameField: View {
    /// The names in the list now.
    let listed: [String]

    /// Takes the names to add, which are never none.
    let add: ([String]) -> Void

    let cancel: () -> Void

    @State private var text: String

    @FocusState private var hasKeyboard: Bool

    /// - Parameter typed: What the field says as it comes up: nothing, but in a preview.
    init(listed: [String], typed: String = "", add: @escaping ([String]) -> Void, cancel: @escaping () -> Void) {
        self.listed = listed
        self.add = add
        self.cancel = cancel
        _text = State(initialValue: typed)
    }

    private static let width: CGFloat = 280

    private var entry: ProgramEntry {
        ProgramEntry(text: text, listed: listed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Program", text: $text, prompt: Text("Program name"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .focused($hasKeyboard)
                .onSubmit(addNames)
                .accessibilityLabel("Program")

            remark
                .font(.callout)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 16, maxHeight: 16, alignment: .leading)

            HStack {
                Spacer()

                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)

                Button("Add", action: addNames)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!entry.canAdd)
            }
        }
        .padding(12)
        .frame(width: Self.width)
        .onAppear {
            hasKeyboard = true
        }
    }

    /// What is wrong with the text, or else what to type.
    @ViewBuilder private var remark: some View {
        if let problem = entry.problem {
            Text(problem.text)
                .foregroundStyle(Color("ProblemText"))
        } else {
            Text("The program’s own name, not an alias for it.")
                .foregroundStyle(.secondary)
        }
    }

    private func addNames() {
        let names = entry.names

        guard !names.isEmpty else {
            return
        }

        add(names)
    }
}

#Preview("Empty") {
    ProgramNameField(listed: ["lazygit"], add: { _ in }, cancel: {})
}

#Preview("A name") {
    ProgramNameField(listed: ["lazygit"], typed: "btop", add: { _ in }, cancel: {})
}

#Preview("With its folder") {
    ProgramNameField(listed: ["lazygit"], typed: "/usr/bin/htop", add: { _ in }, cancel: {})
}

#Preview("Listed already") {
    ProgramNameField(listed: ["lazygit"], typed: "lazygit", add: { _ in }, cancel: {})
}

#Preview("Claude Code") {
    ProgramNameField(listed: ["lazygit"], typed: "claude", add: { _ in }, cancel: {})
}

#Preview("In a popover") {
    Text("+")
        .padding(40)
        .popover(isPresented: .constant(true), arrowEdge: .bottom) {
            ProgramNameField(listed: ["lazygit"], add: { _ in }, cancel: {})
        }
}
