//
//  MachineSheet.swift
//  Zutto
//

import SwiftUI

/// The fields of a machine, new or of the list. What is typed is the sheet's own until
/// Add or Save.
struct MachineSheet: View {
    @State var draft: MachineDraft

    /// Takes the change to the list, or `nil` when there is none.
    let change: (RemotesEdit?) -> Void

    @State private var isRemoving = false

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
                        ? "Zutto knows a machine by its name. Under a new name its group starts anew in the sidebar: nothing selected, nothing collapsed. Its sessions keep running."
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

                        Text(ReleasePage.linked(needs))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .formStyle(.columns)

            HStack {
                if draft.original != nil {
                    Button("Remove…") {
                        isRemoving = true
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
        .modifier(RemoveMachineAlert(name: draft.original?.name ?? "", isPresented: $isRemoving) {
            finish(with: draft.original.map { .remove($0.id) })
        })
    }

    private var title: LocalizedStringKey {
        draft.original.map { "Edit “\($0.name)”" } ?? "New Machine"
    }

    /// What has to be on the machine.
    private var needs: String {
        switch draft.kind {
        case .linux: String(localized: "Needs zutto-session there, of this Zutto’s version: \(ReleasePage.ofThisApp.url)")
        case .mac: String(localized: "Needs Zutto there, opened once, with “Keep tabs running when Zutto quits” on.")
        }
    }

    private func finish(with edit: RemotesEdit?) {
        dismiss()
        change(edit)
    }
}

#Preview("New") {
    MachineSheet(draft: MachineDraft(among: []), change: { _ in })
}

#Preview("Edit") {
    MachineSheet(draft: MachineDraft(of: .sampleMac(), among: [.sampleMac()]), change: { _ in })
}
