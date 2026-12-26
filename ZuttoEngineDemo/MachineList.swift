//
//  MachineList.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// The machines, each with where it stands, the tabs with news of all of them, the way
/// to the form and to this phone's key, and what this app is. Pulled down, it has
/// every machine tried again. Under every page that it leads to, the changes that
/// failed are said until they are put away.
struct MachineList: View {
    @Environment(ZuttoStore.self) private var store
    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            List {
                StorageNotice(storage: store.storage) {
                    store.startOver()
                }

                Section("Machines") {
                    if store.machines.isEmpty {
                        Text("No machine yet")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(store.machines) { machine in
                        NavigationLink(value: Route.machine(machine.id)) {
                            MachineRow(machine: machine)
                        }
                    }
                }

                NewsSection(counts: store.counts, tabs: store.tabsWithNews)

                Section {
                    NavigationLink("This Phone's Key", value: Route.phoneKey)
                }

                BuildSection(build: store.build)
            }
            .refreshable {
                await store.refresh()
            }
            .animation(.default, value: store.machines)
            .navigationTitle("Machines")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .machine(let id): MachinePage(id: id)
                case .workspace(let id): WorkspacePage(id: id)
                case .place(let place): PlacePage(place: place)
                case .tab(let id): TabPage(id: id)
                case .terminal(let id): TerminalPage(id: id)
                case .terminalAgain(let id): TerminalPage(id: id, isSecond: true)
                case .phoneKey: PhoneKeyPage()
                }
            }
            .toolbar {
                Button("Add") {
                    isAdding = true
                }
            }
            .sheet(isPresented: $isAdding) {
                MachineForm(editing: nil)
            }
        }
        .safeAreaInset(edge: .bottom) {
            FailedChangesBar()
        }
    }
}
