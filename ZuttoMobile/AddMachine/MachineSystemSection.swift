//
//  MachineSystemSection.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Whether the machine is a Mac or runs Linux, with what has to be ready there.
struct MachineSystemSection: View {
    @Binding var system: MachineSystem

    var body: some View {
        Section {
            Picker("System", selection: $system) {
                Text("Mac").tag(MachineSystem.mac)
                Text("Linux").tag(MachineSystem.linux)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } footer: {
            Text(system.requirement)
        }
    }
}

#Preview {
    @Previewable @State var system = MachineSystem.mac

    Form {
        MachineSystemSection(system: $system)
    }
}
