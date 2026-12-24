//
//  MachineSheet.swift
//  Zutto
//

import SwiftUI

/// The details of a machine of the list, or the fields of a new one. What is typed and ticked
/// is the sheet's own until Add or Save.
struct MachineSheet: View {
    @State var draft: MachineDraft

    /// The machine as the list has it now, or `nil` for a new one and one that left it.
    let listed: ListedMachine?

    /// Takes the change to the list, or `nil` when there is none, and the fields as they
    /// are.
    let change: (RemotesEdit?, MachineDraft) -> Void

    /// Whether the change was sent: the buttons still work while the sheet goes away.
    @State private var isFinished = false

    @FocusState private var isTypingName: Bool

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            title

            Form {
                if let listed {
                    LabeledContent {
                        VStack(alignment: .leading, spacing: 4) {
                            Toggle("Use this machine", isOn: $draft.isEnabled)

                            Text(listed.checkboxHelp)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } label: {}
                }

                MachineSheetField(
                    label: "Name:",
                    prompt: "build-server",
                    text: $draft.name,
                    explanation: draft.renames
                        ? "Zutto knows a machine by its name. Under a new name its group starts anew in the sidebar: nothing selected, nothing collapsed. \(listed?.header.sessionsWithoutZutto ?? "")"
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
        .onChange(of: listed?.machine.isEnabled, initial: true) { _, isEnabled in
            if let isEnabled {
                draft.follow(isEnabled: isEnabled)
            }
        }
    }

    @ViewBuilder private var title: some View {
        if let listed {
            HStack(spacing: 12) {
                MachineIcon(kind: listed.machine.kind, dot: listed.dot)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(draft.title)
                        .font(.headline)

                    Text(listed.standingWithAgent)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
            }
        } else {
            // A new one, or one that left the list while its sheet is up.
            Text(draft.title)
                .font(.headline)
                .lineLimit(1)
        }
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
    MachineSheet(draft: MachineDraft(among: []), listed: nil, change: { _, _ in })
}

#Preview("Details") {
    let listed = ListedMachine.samples[0]

    MachineSheet(draft: MachineDraft(of: listed.machine, among: [listed.machine]), listed: listed, change: { _, _ in })
}
