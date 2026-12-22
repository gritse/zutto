//
//  MachineHeader.swift
//  Zutto
//

import SwiftUI

/// The header of one group of workspaces in the sidebar: the machine's name, and a
/// warning beside it when the list of machines does not have the machine or its
/// agent was not reached, or its sessions end at logout, or a small spinner while
/// its agent is connected to.
/// A workspace of its group's folders dragged onto it becomes a loose one, while the
/// group has no loose workspace.
/// A right-click offers what can be done on the machine: a new workspace there, a new
/// folder in its group while its catalog's agent answers, and for a machine that is
/// not this Mac, trying its tabs again and logging in to it.
struct MachineHeader: View {
    let section: SidebarSection

    /// Takes what the person asks for on the header.
    let send: (MachineHeaderAction) -> Void

    /// Takes the workspaces dropped on the header.
    let drop: ([Workspace.ID]) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(section.name)
                .lineLimit(1)

            if section.isConnecting {
                ProgressView()
                    .controlSize(.mini)
                    .help(String(localized: "Connecting to the agent on \(section.name)…"))
            }

            if let warning = section.warning {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.yellow)
                    .help(warning)
                    .accessibilityLabel(warning)
            }
        }
        // The whole width of the header takes the right-click, not only its text.
        .frame(maxWidth: .infinity, alignment: .leading)
        // A little more room between the name and the group's first workspace than
        // the sidebar leaves by itself. As much is added above the name: the sidebar
        // draws the header's arrow and its button in the middle of the row, and room
        // on one side alone would move the name away from them.
        .padding(.vertical, 10)
        .contentShape(.rect)
        // A workspace dragged out of a folder onto the header is a loose one, while the
        // group has none.
        .headerDropTarget(isEnabled: section.takesDroppedWorkspaces, drop: drop)
        .contextMenu {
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
                Button("Reconnect") {
                    send(.reconnect)
                }

                Button("Log In…") {
                    send(.logIn)
                }
                .disabled(section.logInUnavailable != nil)

                if let reason = section.logInUnavailable {
                    Text(reason)
                }
            }
        }
    }
}

#Preview {
    List {
        Section {
            Text("Workspace 1")
        } header: {
            MachineHeader(section: SidebarSection(id: .thisMac), send: { _ in }, drop: { _ in })
        }

        Section {
            Text("Workspace 2")
        } header: {
            MachineHeader(section: SidebarSection(id: .machine("Playground")), send: { _ in }, drop: { _ in })
        }

    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 300)
}
