//
//  MachineSection.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// One machine: its name, which collapses it, and what is on it, nothing else. What it
/// had stays while it is not reached, greyed out, and so does what it had when the app
/// ran before, until it tells its list.
struct MachineSection: View {
    @Environment(\.editMode) private var editMode

    let machine: Machine

    /// Whether its list is how it is now, or only being caught up with.
    let isReached: Bool

    let open: () -> Void
    let openTab: (WorkspaceTab.ID) -> Void

    @Environment(\.collapsedItems) private var collapsed

    var body: some View {
        let isExpanded = collapsed.isExpanded(machine.id.rawValue)

        Section {
            if isExpanded.wrappedValue {
                if let items = machine.items {
                    ForEach(items) { item in
                        ListItemRow(item: item, openTab: openTab)
                    }
                    .selectionDisabled(!canSelect)
                    .environment(\.isReached, isReached)

                    if items.isEmpty {
                        Text("No Workspaces")
                            .foregroundStyle(.secondary)
                            .selectionDisabled()
                    }
                }
            }
        } header: {
            MachineSectionHeader(machine: machine, isExpanded: isExpanded) { open() }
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
        MachineSection(machine: machine, isReached: true, open: {}, openTab: { _ in })
    }
    .environment(store)
}
