//
//  MachineSection.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// One machine: its name, which collapses it, what is wrong with it if anything is, and
/// what is on it. What it had stays while it is not reached.
struct MachineSection: View {
    @Environment(\.editMode) private var editMode

    let machine: Machine
    let open: () -> Void
    let openTab: (WorkspaceTab.ID) -> Void

    @State private var isExpanded = true

    var body: some View {
        Section {
            if isExpanded {
                if machine.standing != .connected {
                    MachineStatusRow(notice: ConnectionNotice(machine.standing), open: open)
                        .selectionDisabled()
                }

                if let items = machine.items {
                    ForEach(items) { item in
                        ListItemRow(item: item, openTab: openTab)
                    }
                    .selectionDisabled(!canSelect)

                    if items.isEmpty {
                        Text("No Workspaces")
                            .foregroundStyle(.secondary)
                            .selectionDisabled()
                    }
                }
            }
        } header: {
            MachineSectionHeader(machine: machine, isExpanded: $isExpanded)
        }
    }

    /// Whether a tap ticks a row: a list with a selection has one do so at any time, and
    /// it is to only while the person selects.
    private var canSelect: Bool {
        editMode?.wrappedValue.isEditing == true && machine.takesChanges
    }
}

#Preview {
    let store = ZuttoStore.preview()

    List(store.machines) { machine in
        MachineSection(machine: machine, open: {}, openTab: { _ in })
    }
    .environment(store)
}
