//
//  FolderRow.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A folder in a list: its name behind the folders it is in, and what its tabs say
/// together. It leads to the folder as a place, where what is in it is dragged into
/// another order. It reads the folder's object, so a change of its sums draws this
/// row again and no other.
struct FolderRow: View {
    let folder: WorkspaceFolder

    /// The folders the folder is in, from the top level down.
    let folders: [WorkspaceFolder]

    var body: some View {
        NavigationLink(value: Route.place(.folder(folder.id))) {
            VStack(alignment: .leading) {
                Label((folders + [folder]).map(\.name).joined(separator: " / "), systemImage: "folder")

                CountsLine(counts: folder.counts)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("folder " + folder.name)
        }
    }
}
