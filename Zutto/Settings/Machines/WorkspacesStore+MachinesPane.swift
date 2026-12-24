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
}
