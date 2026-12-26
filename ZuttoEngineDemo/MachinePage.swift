//
//  MachinePage.swift
//  ZuttoEngineDemo
//

import SwiftUI
@_spi(ZuttoEngineDemo) import ZuttoEngine

/// One machine: what it is, where the app stands with it, its workspaces and tabs as
/// Zutto there tells them, which Zutto that is, its connection, its host keys, what is wrong
/// with it and what can be done about that. A tab is dragged to another place of its
/// workspace or into another workspace, and a workspace is made here.
///
/// Each workspace is a section of the list, in the list's order, folders opened out,
/// with nothing in it but its tabs: `WorkspaceSection` says why it must be so. The
/// folders stand before them, each in a row that leads to it as a place.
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

                    if machine.standing == .connected {
                        AgentRows(version: machine.agentVersion, endsAtLogout: machine.endsAtLogout)
                    }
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

                Section("Workspaces and Tabs") {
                    // "Nothing yet" is not "empty": the list is not known until Zutto there told it.
                    if let items = machine.items {
                        MachineCounts(machine: machine)

                        LabeledContent("Takes Changes", value: machine.takesChanges ? "yes" : "no")
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("takes changes")

                        Button("New Workspace") {
                            store.newWorkspace(on: id)
                        }

                        NavigationLink("Arrange Workspaces and Folders", value: Route.place(.topLevel(of: id)))

                        if items.isEmpty {
                            Text("No workspace there")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Not known yet")
                            .foregroundStyle(.secondary)
                    }
                }

                let folders = machine.placedFolders

                if !folders.isEmpty {
                    Section("Folders") {
                        ForEach(folders, id: \.folder.id) { placed in
                            FolderRow(folder: placed.folder, folders: placed.above)
                        }
                    }
                }

                let above = machine.foldersAboveWorkspaces

                ForEach(machine.workspaces ?? []) { workspace in
                    WorkspaceSection(workspace: workspace, folders: above[workspace.id] ?? [])
                }

                ConnectionSection(number: machine.connectionNumber, phase: machine.connectionPhase, isAppThere: machine.isAppThere)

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
            .reorderContainer(for: WorkspaceTab.self, in: Workspace.ID.self) { difference in
                // What the system reports is what the engine's `move` takes.
                store.move(difference.sources, before: difference.destination.position.item, in: difference.destination.collectionID)
            }
            .holdingLists(of: store)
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
