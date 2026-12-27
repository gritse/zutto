//
//  EditingFolderHeader.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A folder over what is in it, while the list is edited.
struct EditingFolderHeader: View {
    let folder: WorkspaceFolder

    var body: some View {
        Label {
            Text(verbatim: folder.name)
        } icon: {
            Image(systemName: "folder")
        }
        .font(.subheadline)
        .textCase(nil)
    }
}

#Preview {
    let store = ZuttoStore.preview()

    if let folder = store.machines[0].items?.allFolders.first {
        EditingFolderHeader(folder: folder)
    }
}
