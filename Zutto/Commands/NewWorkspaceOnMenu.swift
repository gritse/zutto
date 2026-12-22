//
//  NewWorkspaceOnMenu.swift
//  Zutto
//

import SwiftUI

/// The File menu's "New Workspace On", which lists this Mac and the machines a
/// workspace can be made on. The menu has it only while the person lists a machine
/// and has it in use.
///
/// A view of its own, and not a condition in the menu's commands, as
/// `RelayCommandButtons` is: its body is read again when the machines change.
struct NewWorkspaceOnMenu: View {
    /// The store of the window, or `nil` when the app has no window to act on.
    let store: WorkspacesStore?

    var body: some View {
        if let store, !store.machinesOffered.isEmpty {
            Menu("New Workspace On") {
                NewWorkspaceOnItems(machines: store.machinesOffered) { section in
                    store.send(.machine(section, .newWorkspace))
                }
            }
            .disabled(store.isSettingsWindowInFront)
        }
    }
}

#Preview {
    VStack {
        NewWorkspaceOnMenu(store: .preview())
        NewWorkspaceOnMenu(store: nil)
    }
    .padding()
}
