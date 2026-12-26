//
//  ConnectMachineForm.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// How the connection to a machine goes: where it stands, what can be done where it
/// failed, this iPhone's key when that is what is missing, and removing a machine that
/// is in the list.
struct ConnectMachineForm: View {
    @Environment(ZuttoStore.self) private var store

    let machine: Machine
    let isSaved: Bool
    let edit: () -> Void
    let remove: () -> Void

    var body: some View {
        Form {
            ConnectionNoticeSection(notice: ConnectionNotice(machine.standing), said: trouble?.said)

            if let trouble {
                TroubleActionsSection(trouble: trouble, tryAgain: { store.tryAgain(machine.id) }, edit: edit)
            }

            if trouble?.remedy == .showPhoneKey {
                PhoneKeySection(key: store.phoneKey, makeNewKey: { store.makeNewPhoneKey() })
            }

            if machine.endsAtLogout {
                EndsAtLogoutSection()
            }

            if isSaved, machine.standing != .connected {
                Section {
                    Button("Remove Machine", role: .destructive) { remove() }
                }
            }
        }
        .animation(.default, value: machine.standing)
    }

    private var trouble: Trouble? {
        guard case .troubled(let trouble) = machine.standing else {
            return nil
        }

        return trouble
    }
}

#Preview {
    let store = ZuttoStore.preview(.loginRefused)

    ConnectMachineForm(machine: store.machines[0], isSaved: false, edit: {}, remove: {})
        .environment(store)
}
