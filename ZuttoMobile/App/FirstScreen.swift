//
//  FirstScreen.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What the app shows until its screens are drawn: what the store says, as plain text
/// in a system list. It is here so that the app starts, a preview draws and the tests
/// have an app to run in, and it goes whole with the first real screen.
///
/// Nothing of it is a model for one: a real row is a view of its own that is handed
/// one object, so that a change draws that row again and no other.
struct FirstScreen: View {
    @Environment(ZuttoStore.self) private var store

    let open: (Machine) -> Void

    var body: some View {
        List {
            Section("Machines") {
                if store.machines.isEmpty {
                    Text("No machine yet")
                        .foregroundStyle(.secondary)
                }

                ForEach(store.machines) { machine in
                    MachineRow(machine: machine, open: open)
                        .swipeActions {
                            Button("Remove", systemImage: "trash", role: .destructive) {
                                store.remove(machine.id)
                            }
                        }
                }
            }

            Section("This App") {
                LabeledContent("Version", value: "\(store.build.version) (\(store.build.number))")
                LabeledContent("Commit", value: store.build.commit ?? "not known")
                LabeledContent("Reaches", value: store.build.reachesDebugAgents ? "Debug Zuttos" : "your Zuttos")
                LabeledContent("Data", value: store.isMadeUp ? "made up" : "real")
            }
        }
    }
}

#Preview {
    FirstScreen { _ in }
        .environment(ZuttoStore.preview())
}
