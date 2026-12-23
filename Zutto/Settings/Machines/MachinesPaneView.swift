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

    /// What the last sheet was sent with: it comes back when the person says no to the
    /// question about its change.
    @State private var sent: (edit: RemotesEdit, draft: MachineDraft)?

    /// The machine added last, to be scrolled to once it is in the list.
    @State private var added: RemoteMachine.ID?

    var body: some View {
        let pane = store.machinesPane

        VStack(alignment: .leading, spacing: 12) {
            Text("Other Macs and Linux machines whose workspaces and tabs Zutto shows beside this Mac’s, reached with your own ssh.")
                .font(.callout)
                .foregroundStyle(.secondary)

            ScrollViewReader { list in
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
                .onChange(of: pane.machines.last?.id) { _, last in
                    if let last, last == added {
                        list.scrollTo(last)
                    }
                }
            }
            // With the file's problems under it the window still has to fit a small screen.
            .frame(height: pane.notice == nil ? 300 : 220)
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
                ScrollView {
                    RemotesNoticeView(notice: notice)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 120)
            }
        }
        .sheet(item: $draft) { draft in
            MachineSheet(draft: draft, sessionsWithoutZutto: pane.machines[id: draft.original?.id ?? ""]?.header.sessionsWithoutZutto) { edit, draft in
                sent = edit.map { ($0, draft) }
                change(edit)
            }
        }
        .modifier(RemotesQuestionAlert(question: $store.settingsRemotesQuestion) {
            store.send(.remotes(.changeConfirmed))
        } decline: { question in
            if let sent, sent.edit == question.edit {
                draft = sent.draft
            }
        })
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
        if case .add(let machine) = edit {
            added = machine.id
        }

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
