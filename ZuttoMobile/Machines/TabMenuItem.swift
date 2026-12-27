//
//  TabMenuItem.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A tab in the menu of its workspace: its name, and what its program does in words, as
/// a menu has room for one icon, which says the program.
struct TabMenuItem: View {
    let tab: WorkspaceTab
    let open: () -> Void

    var body: some View {
        Button { open() } label: {
            Text(verbatim: tab.label)

            if let signal = tab.signal {
                Text(signal.words)
            }

            icon
        }
    }

    /// Which program it is. A menu draws it in the colour of its text.
    private var icon: Image {
        tab.runsClaudeCode ? Image(.claudeLogo) : Image(systemName: "terminal")
    }
}

#Preview {
    let store = ZuttoStore.preview()

    Menu("Tabs") {
        ForEach(store.machines[0].workspaces?.first?.tabs ?? []) { tab in
            TabMenuItem(tab: tab) {}
        }
    }
}
