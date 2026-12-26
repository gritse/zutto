//
//  FolderRows.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A folder: its name, what its tabs say together, and what is in it, which can be
/// shut. It reads the folder's object, so a change of its sums draws this row again
/// and no other.
struct FolderRows: View {
    let folder: WorkspaceFolder

    @State private var isOpen = true

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            NavigationLink("Arrange " + folder.name, value: Route.place(.folder(folder.id)))
                .font(.footnote)

            ItemRows(items: folder.items)
        } label: {
            VStack(alignment: .leading) {
                Label(folder.name, systemImage: "folder")

                CountsLine(counts: folder.counts)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("folder " + folder.name)
        }
    }
}
