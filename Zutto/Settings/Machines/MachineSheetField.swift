//
//  MachineSheetField.swift
//  Zutto
//

import SwiftUI

/// A text of a machine with what it is for under it, or what is wrong with it.
struct MachineSheetField: View {
    let label: LocalizedStringKey
    let prompt: LocalizedStringKey
    @Binding var text: String
    let explanation: LocalizedStringKey
    let problem: String?

    var body: some View {
        LabeledContent(label) {
            VStack(alignment: .leading, spacing: 4) {
                TextField(label, text: $text, prompt: Text(prompt))
                    .labelsHidden()

                Group {
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle")
                    } else {
                        Text(explanation)
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#Preview {
    Form {
        MachineSheetField(label: "Name:", prompt: "build-server", text: .constant(""), explanation: "What the sidebar calls its group.", problem: nil)
        MachineSheetField(label: "Name:", prompt: "build-server", text: .constant("a"), explanation: "", problem: "Another machine is called “a”.")
    }
    .formStyle(.columns)
    .padding()
}
