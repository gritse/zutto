//
//  MachineSheet.swift
//  Zutto
//

import SwiftUI

/// The fields of a machine, new or of the list. What is typed is the sheet's own until
/// Add or Save.
struct MachineSheet: View {
    @State var draft: MachineDraft

    /// What becomes of the machine's sessions without Zutto, when that is known.
    let sessionsWithoutZutto: String?

    /// Takes the change to the list, or `nil` when there is none, and the fields as they
    /// are.
    let change: (RemotesEdit?, MachineDraft) -> Void

    /// Whether the change was sent: the buttons still work while the sheet goes away.
    @State private var isFinished = false

    @FocusState private var isTypingName: Bool

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.headline)

            Form {
                MachineSheetField(
                    label: "Name:",
                    prompt: "build-server",
                    text: $draft.name,
                    explanation: draft.renames
                        ? "Zutto knows a machine by its name. Under a new name its group starts anew in the sidebar: nothing selected, nothing collapsed. \(sessionsWithoutZutto ?? "")"
                        : "What the sidebar calls its group.",
                    problem: draft.nameProblem
                )
                .focused($isTypingName)

                MachineSheetField(
                    label: "Destination:",
                    prompt: "user@host",
                    text: $draft.destination,
                    explanation: "What you would type after ssh: a Host from ~/.ssh/config, user@host, a host name or an address. Your keys, ports and jump hosts apply.",
                    problem: draft.destinationProblem
                )

                LabeledContent("Kind:") {
                    VStack(alignment: .leading, spacing: 4) {
                        Picker("Kind:", selection: $draft.kind) {
                            Text("Linux").tag(RemoteMachineKind.linux)
                            Text("Mac").tag(RemoteMachineKind.mac)
                        }
                        .pickerStyle(.radioGroup)
                        .horizontalRadioGroupLayout()
                        .labelsHidden()

                        Text(draft.needs)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .formStyle(.columns)

            HStack {
                if let original = draft.original {
                    Button("Remove…") {
                        finish(with: .remove(original.id))
                    }
                }

                Spacer()

                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(draft.original == nil ? "Add" : "Save") {
                    finish(with: draft.edit)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.isComplete)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear { isTypingName = true }
    }

    private var title: LocalizedStringKey {
        draft.original.map { "Edit “\($0.name)”" } ?? "New Machine"
    }

    private func finish(with edit: RemotesEdit?) {
        guard !isFinished else {
            return
        }

        isFinished = true
        dismiss()
        change(edit, draft)
    }
}

#Preview("New") {
    MachineSheet(draft: MachineDraft(among: []), sessionsWithoutZutto: nil, change: { _, _ in })
}

#Preview("Edit") {
    MachineSheet(draft: MachineDraft(of: .sampleMac(), among: [.sampleMac()]), sessionsWithoutZutto: "Its sessions keep running.", change: { _, _ in })
}
