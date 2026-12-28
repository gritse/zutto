//
//  MachineForm.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The form's sections: what the machine is, how it is reached, and this iPhone's key.
struct MachineForm: View {
    @Environment(ZuttoStore.self) private var store

    @Binding var draft: MachineDraft
    let problems: [MachineDraft.Field: MachineDraft.Problem]

    var body: some View {
        Form {
            MachineSystemSection(system: $draft.system)
            MachineFieldsSection(draft: $draft, problems: problems)

            if store.isDemo {
                DemoKeySection()
            } else {
                PhoneKeySection(key: store.phoneKey, makeNewKey: { store.makeNewPhoneKey() })
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

#Preview {
    @Previewable @State var draft = MachineDraft.sample

    MachineForm(draft: $draft, problems: [:])
        .environment(ZuttoStore.preview(.firstLaunch))
}
