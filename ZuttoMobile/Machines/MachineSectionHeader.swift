//
//  MachineSectionHeader.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A machine's name as a title over what is on it: a tap collapses and expands it, as a
/// folder. While it is collapsed it has the most urgent signal of its workspaces. What
/// is wrong with the machine is behind a button of its own.
struct MachineSectionHeader: View {
    let machine: Machine
    @Binding var isExpanded: Bool
    let open: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button {
                withAnimation {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    MachineTitle(machine: machine)

                    if !isExpanded, machine.trouble == nil {
                        MachineSummary(machine: machine)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))

            if machine.trouble != nil || machine.warnsOfLogout {
                MachineTroubleButton(trouble: machine.trouble) { open() }
            }
        }
        .buttonStyle(.plain)
        .textCase(nil)
    }
}

#Preview {
    @Previewable @State var isExpanded = false
    let store = ZuttoStore.preview(.troubles)

    VStack {
        ForEach(store.machines) { machine in
            MachineSectionHeader(machine: machine, isExpanded: $isExpanded) {}
        }
    }
    .padding()
}
