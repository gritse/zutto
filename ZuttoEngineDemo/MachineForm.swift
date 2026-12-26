//
//  MachineForm.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// The form of a machine, new or edited: its fields, what will not do under each, and
/// Save, which is greyed out while anything will not do.
struct MachineForm: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let id: Machine.ID?

    @State private var draft: MachineDraft

    /// - Parameter machine: The machine to edit, or `nil` for a new one.
    init(editing machine: Machine?) {
        id = machine?.id
        _draft = State(initialValue: machine.map(MachineDraft.init) ?? MachineDraft())
    }

    var body: some View {
        let problems = store.problems(in: draft, editing: id)

        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $draft.name)
                        .accessibilityIdentifier("name")

                    ProblemLine(problem: problems[.name])
                }

                Section {
                    TextField("Host", text: $draft.host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .accessibilityIdentifier("host")

                    ProblemLine(problem: problems[.host])

                    TextField("Port", text: $draft.port)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("port")

                    ProblemLine(problem: problems[.port])

                    TextField("User", text: $draft.user)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("user")

                    ProblemLine(problem: problems[.user])
                }

                Section {
                    Picker("System", selection: $draft.system) {
                        ForEach(MachineSystem.allCases, id: \.self) { system in
                            Text(system.words)
                        }
                    }
                }
            }
            .navigationTitle(id == nil ? "New Machine" : "Edit Machine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!problems.isEmpty)
                }
            }
        }
    }

    /// Saves the machine. It is in the list when this returns, so the form goes at once.
    private func save() {
        if let id {
            if store.change(id, to: draft) {
                dismiss()
            }
        } else if let added = store.add(draft) {
            store.save(added)
            dismiss()
        }
    }
}
