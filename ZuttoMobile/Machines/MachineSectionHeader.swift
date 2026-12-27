//
//  MachineSectionHeader.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A machine's name as a title over what is on it: a tap collapses and expands it, as a
/// folder. While it is collapsed it says what its rows would: that it is not connected,
/// or the most urgent signal of its workspaces.
struct MachineSectionHeader: View {
    let machine: Machine
    @Binding var isExpanded: Bool

    var body: some View {
        Button {
            withAnimation {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                MachineTitle(name: machine.name)

                if !isExpanded {
                    MachineSummary(machine: machine)
                }
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .textCase(nil)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
    }
}

#Preview {
    @Previewable @State var isExpanded = false
    let store = ZuttoStore.preview()

    MachineSectionHeader(machine: store.machines[0], isExpanded: $isExpanded)
        .padding()
}
