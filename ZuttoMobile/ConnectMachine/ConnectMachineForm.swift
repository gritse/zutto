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

    @State private var isRemoving = false

    var body: some View {
        Form {
            ConnectionNoticeSection(notice: ConnectionNotice(machine.standing), said: machine.trouble?.said)

            if let trouble = machine.trouble {
                TroubleActionsSection(trouble: trouble, tryAgain: { store.tryAgain(machine.id) }, edit: edit)
            }

            if machine.trouble?.remedy == .showPhoneKey, !store.isDemo {
                PhoneKeySection(key: store.phoneKey, makeNewKey: { store.makeNewPhoneKey() })
            }

            if machine.endsAtLogout {
                EndsAtLogoutSection()
            }

            if isSaved {
                Section {
                    Button("Remove Machine…", role: .destructive) { isRemoving = true }
                        .modifier(RemoveMachineQuestion(name: machine.name, isPresented: $isRemoving, remove: remove))
                }
            }
        }
        .animation(.default, value: machine.standing)
    }
}

#Preview {
    let store = ZuttoStore.preview(.loginRefused)

    ConnectMachineForm(machine: store.machines[0], isSaved: false, edit: {}, remove: {})
        .environment(store)
}
