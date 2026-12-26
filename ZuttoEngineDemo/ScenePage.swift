//
//  ScenePage.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A whole store on one page: every machine with where the app stands with it, what
/// is wrong, the host key it asks about and its list, then the tabs with news and
/// what failed. It is the page a made-up scene is looked at on, and reads only what
/// any screen reads.
struct ScenePage: View {
    @Environment(ZuttoStore.self) private var store

    let title: String

    var body: some View {
        List {
            StorageNotice(storage: store.storage) {
                store.startOver()
            }

            if store.machines.isEmpty {
                Section("Machines") {
                    Text("No machine yet")
                        .foregroundStyle(.secondary)

                    PhoneKeyLine(key: store.phoneKey)
                }
            }

            ForEach(store.machines) { machine in
                Section(machine.name) {
                    NavigationLink(value: Route.machine(machine.id)) {
                        MachineRow(machine: machine)
                    }

                    MachineNotes(machine: machine)

                    // "Nothing yet" is not "empty".
                    if let items = machine.items {
                        if items.isEmpty {
                            Text("No workspace there")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Its list is not known yet")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(machine.placedFolders, id: \.folder.id) { placed in
                        FolderRow(folder: placed.folder, folders: placed.above)
                    }
                }

                let above = machine.foldersAboveWorkspaces

                ForEach(machine.workspaces ?? []) { workspace in
                    WorkspaceSection(workspace: workspace, folders: above[workspace.id] ?? [])
                }
            }

            NewsSection(counts: store.counts, tabs: store.tabsWithNews)
        }
        .refreshable {
            await store.refresh()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            DirectorMenu()
        }
    }
}
