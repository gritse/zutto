//
//  WorkspaceColorPicker.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The colours of a workspace's icon, as a menu in its menu, with a tick at the one it has.
struct WorkspaceColorPicker: View {
    @Environment(ZuttoStore.self) private var store

    let workspace: Workspace.ID

    var body: some View {
        @Bindable var store = store

        Picker("Color", systemImage: "paintpalette", selection: $store[colorOf: workspace]) {
            Text("Default")
                .tag(WorkspaceColor?.none)

            ForEach(WorkspaceColor.allCases, id: \.self) { color in
                Label {
                    Text(color.name)
                } icon: {
                    color.dot
                }
                .tag(WorkspaceColor?.some(color))
            }
        }
        .pickerStyle(.menu)
    }
}

#Preview {
    let store = ZuttoStore.preview()

    Menu("Workspace") {
        if let workspace = store.machines[0].workspaces?.first {
            WorkspaceColorPicker(workspace: workspace.id)
        }
    }
    .environment(store)
}
