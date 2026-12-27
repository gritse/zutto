//
//  EditingMachineHeader.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A machine while the list is edited: its name, and the buttons that edit and remove it.
struct EditingMachineHeader: View {
    @Environment(ZuttoStore.self) private var store

    let machine: Machine
    let edit: () -> Void

    @State private var isRemoving = false

    var body: some View {
        HStack(spacing: 0) {
            MachineTitle(name: machine.name)

            Button { edit() } label: {
                Image(systemName: "pencil")
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .foregroundStyle(.tint)
            .accessibilityLabel(Text("Edit \(machine.name)"))

            Button { isRemoving = true } label: {
                Image(systemName: "trash")
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .foregroundStyle(.red)
            .accessibilityLabel(Text("Remove \(machine.name)"))
            .confirmationDialog(Text("Remove “\(machine.name)”?"), isPresented: $isRemoving, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    withAnimation {
                        store.remove(machine.id)
                    }
                }
            } message: {
                Text("It goes from this iPhone only. What runs on the machine is not touched.")
            }
        }
        .buttonStyle(.plain)
        .font(.body)
        .textCase(nil)
    }
}

#Preview {
    let store = ZuttoStore.preview()

    EditingMachineHeader(machine: store.machines[0]) {}
        .padding()
        .environment(store)
}
