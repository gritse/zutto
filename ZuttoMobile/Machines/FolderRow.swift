//
//  FolderRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A folder, which a tap expands and collapses in place, and ticks while the person
/// selects. While it is collapsed it has the most urgent signal of
/// what is in it.
struct FolderRow: View {
    @Environment(\.editMode) private var editMode

    let folder: WorkspaceFolder
    let openTab: (WorkspaceTab.ID) -> Void

    @State private var isExpanded = true

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            ForEach(folder.items) { item in
                ListItemRow(item: item, openTab: openTab)
            }
        } label: {
            ZStack {
                if editMode?.wrappedValue.isEditing == true {
                    label
                } else {
                    Button { toggle() } label: { label }
                        .buttonStyle(.plain)
                }
            }
            .modifier(FolderActions(folder: folder))
        }
    }

    private var label: some View {
        ListRowLabel(
            title: folder.name,
            icon: .folder,
            signal: isExpanded ? nil : folder.signal
        )
        .contentShape(.rect)
    }

    private func toggle() {
        withAnimation {
            isExpanded.toggle()
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    List(store.machines[0].items ?? []) { item in
        if case .folder(let folder) = item {
            FolderRow(folder: folder) { _ in }
        }
    }
    .environment(store)
}
