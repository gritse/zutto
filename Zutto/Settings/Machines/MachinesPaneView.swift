//
//  MachinesPaneView.swift
//  Zutto
//

import SwiftUI

/// The Machines tab: the machines of `remotes.json`, how each stands, and what is wrong
/// with the file. A change is written at once. Dragging a row puts its machine elsewhere
/// in the list, and in the sidebar with it.
struct MachinesPaneView: View {
    @Bindable var store: WorkspacesStore

    /// The machine whose sheet is up, or a new one.
    @State private var draft: MachineDraft?

    var body: some View {
        let pane = store.machinesPane

        VStack(alignment: .leading, spacing: 12) {
            Text("Other Macs and Linux machines whose workspaces and tabs Zutto shows beside this Mac’s, reached with your own ssh.")
                .font(.callout)
                .foregroundStyle(.secondary)

            List {
                ForEach(pane.machines) { listed in
                    ListedMachineRow(listed: listed, isOn: $store[usesMachine: listed.id]) { action in
                        apply(action, to: listed.machine, in: pane)
                    }
                }
                .onMove { places, target in
                    change(pane.edit(moving: places, to: target))
                }
            }
            .frame(height: 300)
            .border(.separator)
            .overlay {
                if pane.hasNoMachines {
                    Text("No machines yet.")
                        .foregroundStyle(.secondary)
                }
            }

            Button("Add Machine…") {
                draft = pane.draft()
            }

            Text("Kept in remotes.json, beside the config. Drag a machine to give it another place in the sidebar.")
                .font(.callout)
                .foregroundStyle(.secondary)

            if let notice = pane.notice {
                // However much is wrong with the file, the window has to fit the screen.
                ScrollView {
                    RemotesNoticeView(notice: notice)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 140)
            }
        }
        .sheet(item: $draft) { draft in
            MachineSheet(draft: draft, change: change)
        }
    }

    private func apply(_ action: ListedMachineAction, to machine: RemoteMachine, in pane: MachinesPane) {
        switch action {
        case .edit: draft = pane.draft(of: machine)
        case .reconnect: store.send(.machine(.machine(machine.id), .reconnect))
        case .logIn: store.send(.machine(.machine(machine.id), .logIn))
        case .moveUp: change(pane.edit(moving: machine.id, by: -1))
        case .moveDown: change(pane.edit(moving: machine.id, by: 1))
        }
    }

    private func change(_ edit: RemotesEdit?) {
        if let edit {
            store.send(.remotes(.changed(edit)))
        }
    }
}

#Preview {
    MachinesPaneView(store: .preview(machines: [.sampleMac(), .sample(isEnabled: false)]))
        .padding()
        .frame(width: 680)
}
