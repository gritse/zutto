//
//  ConnectMachinePage.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Connecting to a machine, one thing at a time: whether its host key is its own, then
/// how the login goes, and what the person can do where it fails.
struct ConnectMachinePage: View {
    @Environment(ZuttoStore.self) private var store

    let id: Machine.ID

    /// Whether the machine is being added, and not one of the list.
    let isNew: Bool

    let edit: () -> Void
    let addAnother: () -> Void
    let finish: () -> Void

    /// Whether a new machine was connected, which is what adding it was for. It stays so
    /// when the connection goes meanwhile: the machine is saved.
    @State private var wasAdded = false

    /// Whether the screen about notifications is over this one.
    @State private var showsNotifications = false

    var body: some View {
        ZStack {
            // It is gone for the moment in which the sheet of a removed machine closes.
            if let machine = store.machine(id) {
                if wasAdded {
                    MachineAddedScreen(
                        name: machine.name,
                        endsAtLogout: machine.endsAtLogout,
                        openNotifications: offersNotifications ? { showsNotifications = true } : nil,
                        finish: finish,
                        addAnother: addAnother
                    )
                } else if let question = machine.hostKeyQuestion {
                    HostKeyScreen(question: question, trust: { store.trust(question) }, cancel: edit)
                } else {
                    ConnectMachineForm(machine: machine, isSaved: isSaved, edit: edit, remove: { remove() })
                }
            }
        }
        .navigationTitle(wasAdded ? "" : store.machine(id)?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        // Back is the form, a step only for a machine that is still being added.
        .navigationBarBackButtonHidden(isSaved)
        .sensoryFeedback(.success, trigger: wasAdded) { _, wasAdded in wasAdded }
        .sensoryFeedback(.error, trigger: hasFailed) { _, hasFailed in hasFailed }
        .onChange(of: isConnected, initial: true) {
            if isNew, isConnected, !wasAdded {
                wasAdded = true
                MachineAddedSound.play()
            }
        }
        .sheet(isPresented: $showsNotifications) {
            NotificationsSheet()
        }
        .toolbar {
            ConnectMachineToolbar(isShown: isSaved && !isAsking && !wasAdded, finish: finish)
        }
    }

    /// Whether something is wrong. The question about a host key is no failure, and one
    /// that stays through the tries the engine makes by itself is one failure.
    private var hasFailed: Bool {
        store.machine(id).map { ConnectionNotice($0.standing).look == .problem } ?? false
    }

    /// Whoever has them on knows of them, and the demo sends none. The way there stays while the
    /// person is there and turns them on.
    private var offersNotifications: Bool {
        !store.isDemo && (!store.notifications.isOn || showsNotifications)
    }

    private var isConnected: Bool {
        store.machine(id)?.standing == .connected
    }

    /// Whether the host key's question is what is shown.
    private var isAsking: Bool {
        store.machine(id)?.hostKeyQuestion != nil
    }

    /// Whether the machine is in the list: it was before, or was connected by now.
    private var isSaved: Bool {
        store.newMachine?.id != id
    }

    private func remove() {
        finish()
        store.remove(id)
    }
}

#Preview("Host key to compare") {
    let store = ZuttoStore.preview(.hostKeyUnknown)

    NavigationStack {
        ConnectMachinePage(id: store.machines[0].id, isNew: true, edit: {}, addAnother: {}, finish: {})
    }
    .environment(store)
}

#Preview("Name not found") {
    let store = ZuttoStore.preview([PreviewMachine("Studio", standing: .troubled(Trouble(.unknownName)), items: nil)])

    NavigationStack {
        ConnectMachinePage(id: store.machines[0].id, isNew: true, edit: {}, addAnother: {}, finish: {})
    }
    .environment(store)
}

#Preview("Login refused") {
    let store = ZuttoStore.preview(.loginRefused)

    NavigationStack {
        ConnectMachinePage(id: store.machines[0].id, isNew: true, edit: {}, addAnother: {}, finish: {})
    }
    .environment(store)
}

#Preview("Connected") {
    let store = ZuttoStore.preview([PreviewMachine("Studio")])

    NavigationStack {
        ConnectMachinePage(id: store.machines[0].id, isNew: true, edit: {}, addAnother: {}, finish: {})
    }
    .environment(store)
}

#Preview("Connecting") {
    let store = ZuttoStore.preview(.connecting)

    NavigationStack {
        ConnectMachinePage(id: store.machines[0].id, isNew: true, edit: {}, addAnother: {}, finish: {})
    }
    .environment(store)
}
