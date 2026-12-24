//
//  MachineHeaderMenu.swift
//  Zutto
//

import SwiftUI

/// What a right-click on a group's header offers: a workspace and a folder in the group,
/// and for a machine in the list, reaching its agent again, logging in to it and switching
/// it off.
struct MachineHeaderMenu: View {
    let section: SidebarSection

    /// Takes what the person chose.
    let send: (MachineHeaderAction) -> Void

    var body: some View {
        if section.takesNewWorkspaces {
            Button("New Workspace") {
                send(.newWorkspace)
            }
        }

        if section.takesNewFolders {
            Button("New Folder…") {
                send(.newFolderRequested)
            }
        }

        // Also for a machine whose agent is not reached: trying it again is what
        // there is to do.
        if section.offersConnecting {
            MachineConnectingItems(section: section) {
                send(.reconnect)
            } logIn: {
                send(.logIn)
            } disable: {
                send(.disable)
            }
        }
    }
}

#Preview {
    Menu("Playground") {
        MachineHeaderMenu(section: SidebarSection(id: .machine("Playground"), takesNewFolders: true), send: { _ in })
    }
    .padding()
}
