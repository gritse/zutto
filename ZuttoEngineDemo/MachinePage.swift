//
//  MachinePage.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// One machine: what it is, where the app stands with it, its host keys, what is
/// wrong with it and what can be done about that.
struct MachinePage: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let id: Machine.ID

    @State private var isEditing = false
    @State private var isRemoving = false

    var body: some View {
        if let machine = store.machine(id) {
            List {
                Section("Standing") {
                    StandingLabel(standing: machine.standing)
                }

                if case .troubled(let trouble) = machine.standing {
                    TroubleSection(trouble: trouble, tryAgain: { store.tryAgain(id) }, edit: { isEditing = true })
                }

                if let question = machine.hostKeyQuestion {
                    HostKeyQuestionSection(question: question) {
                        store.trust(question)
                    }
                }

                if let changed = machine.changedHostKey {
                    Section("The Host Key It Shows Now") {
                        HostKeyRows(key: changed)
                        Text("Nothing trusts this key. If the machine was set up anew, remove it here and add it again.")
                    }
                }

                Section {
                    Button("Ask the Machine Again") {
                        store.tryAgain(id)
                    }

                    Button("Edit…") {
                        isEditing = true
                    }

                    Button("Remove…", role: .destructive) {
                        isRemoving = true
                    }
                    .confirmationDialog("Remove \(machine.name)? Its sessions run on.", isPresented: $isRemoving, titleVisibility: .visible) {
                        Button("Remove", role: .destructive) {
                            store.remove(id)
                        }
                    }
                }

                if let key = machine.hostKey {
                    Section("Trusted Host Key") {
                        HostKeyRows(key: key)
                    }
                }

                Section("Machine") {
                    LabeledContent("Name", value: machine.name)
                    LabeledContent("Host", value: machine.host)
                    LabeledContent("Port", value: machine.port.formatted(.number.grouping(.never)))
                    LabeledContent("User", value: machine.user)
                    LabeledContent("System", value: machine.system.words)
                }

                Section("How Far It Got") {
                    StageRows(standing: machine.standing)
                }
            }
            .navigationTitle(machine.name)
            .sheet(isPresented: $isEditing) {
                MachineForm(editing: machine)
            }
        } else {
            Text("This machine is gone.")
                .onAppear {
                    dismiss()
                }
        }
    }
}
