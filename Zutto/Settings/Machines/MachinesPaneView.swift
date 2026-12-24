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

    /// The sheet the last change was made in, if it was one: it comes back when the person
    /// says no to the question about it.
    @State private var sent: MachineDraft?

    /// The machine added last, to be scrolled to once it is in the list.
    @State private var added: RemoteMachine.ID?

    var body: some View {
        let pane = store.machinesPane

        VStack(alignment: .leading, spacing: 12) {
            Text("Other Macs and Linux machines whose workspaces are in the sidebar, reached with your own ssh.")
                .font(.callout)
                .foregroundStyle(.secondary)

            // Of a file that could not be read it is not known that it lists none.
            if !pane.machines.isEmpty || pane.hasNoMachines {
                MachinesGroup(machines: pane.machines, added: added) { machine, target in
                    change(.move(machine, before: target))
                } send: { action, listed in
                    apply(action, to: listed.machine, in: pane)
                }
            }

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Kept in remotes.json, beside the config. Drag a machine to move it in the sidebar.")
                        .foregroundStyle(.secondary)

                    if let notice = pane.notice {
                        ShortTextButton(text: notice.shortText) { _ in
                            ScrollView {
                                RemotesNoticeView(notice: notice)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxHeight: 300)
                        }
                        // Another popover for another text: the same one would keep its height.
                        .id(notice.failure.map { [$0] } ?? notice.ignored)
                    }
                }
                .font(.callout)

                Spacer()

                Button("Add Machine…") {
                    draft = pane.draft()
                }
            }
        }
        .sheet(item: $draft) { draft in
            MachineSheet(draft: draft, listed: draft.original.flatMap { pane.machines[id: $0.id] }) { edit, draft in
                change(edit, from: draft)
            }
        }
        .modifier(RemotesQuestionAlert(question: $store.settingsRemotesQuestion) {
            store.send(.remotes(.changeConfirmed))
        } decline: { _ in
            draft = sent
        })
    }

    private func apply(_ action: ListedMachineAction, to machine: RemoteMachine, in pane: MachinesPane) {
        switch action {
        case .showDetails: draft = pane.draft(of: machine)
        case .reconnect: store.send(.machine(.machine(machine.id), .reconnect))
        case .logIn: store.send(.machine(.machine(machine.id), .logIn))
        case .setEnabled(let isEnabled): change(.change(machine.id, MachineChange(isEnabled: isEnabled)))
        case .remove: change(.remove(machine.id))
        case .moveUp: change(pane.edit(moving: machine.id, by: -1))
        case .moveDown: change(pane.edit(moving: machine.id, by: 1))
        }
    }

    /// Sends a change of the list, if it is one.
    ///
    /// - Parameter draft: The sheet it was made in, which comes back when the person says no
    ///   to the question about it.
    private func change(_ edit: RemotesEdit?, from draft: MachineDraft? = nil) {
        guard let edit else {
            return
        }

        if case .add(let machine) = edit {
            added = machine.id
        }

        sent = draft
        store.send(.remotes(.changed(edit)))
    }
}

#Preview {
    MachinesPaneView(store: .preview(machines: [.sampleMac(), .sample(isEnabled: false)]))
        .padding()
        .frame(width: 680)
}
