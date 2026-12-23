//
//  WorkspacesStore+MachinesPane.swift
//  Zutto
//

extension WorkspacesStore {
    var machinesPane: MachinesPane {
        observed(\.machinesPane, as: \.machinesPane)
    }

    /// The question before a change of the list, asked in the settings window. Dismissing
    /// it changes nothing.
    var settingsRemotesQuestion: RemotesQuestion? {
        get {
            observed(\.settingsRemotesQuestion, as: \.settingsRemotesQuestion)
        }
        set {
            if newValue == nil {
                send(.remotes(.changeDeclined))
            }
        }
    }

    /// Whether a machine of the list is in use. Setting it writes that into the file.
    subscript(usesMachine id: RemoteMachine.ID) -> Bool {
        get {
            machinesPane.machines.first { $0.id == id }?.machine.isEnabled ?? false
        }
        set {
            send(.remotes(.changed(.change(id, MachineChange(isEnabled: newValue)))))
        }
    }
}
