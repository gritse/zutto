//
//  MachineRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A machine in the list, with where its connection stands: what is wrong is said here,
/// and the row leads to what can be done about it.
struct MachineRow: View {
    let machine: Machine
    let open: (Machine) -> Void

    var body: some View {
        let notice = ConnectionNotice(machine.standing)

        Button {
            open(machine)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(machine.name)
                        .foregroundStyle(.primary)

                    Text(notice.look == .problem ? notice.text ?? notice.title : notice.title)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                MachineRowSymbol(look: notice.look)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    let store = ZuttoStore.preview(.troubles)

    List(store.machines) { machine in
        MachineRow(machine: machine) { _ in }
    }
}
