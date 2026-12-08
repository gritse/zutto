//
//  MachineHeader.swift
//  Hangar
//

import SwiftUI

/// The header of one group of workspaces in the sidebar: the machine's name, and a
/// warning beside it when the list of machines does not have the machine or a Mac's
/// agent was not reached, or a small spinner while a Mac's agent is connected to.
/// A right-click offers what can be done on the machine: a new workspace there, and
/// for a machine that is not this Mac, trying its tabs again and logging in to it.
struct MachineHeader: View {
    let section: SidebarSection

    /// Takes what the person asks for on the header.
    let send: (MachineHeaderAction) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(section.name)
                .lineLimit(1)

            if section.isConnecting {
                ProgressView()
                    .controlSize(.mini)
                    .help(String(localized: "Connecting to Hangar on \(section.name)…"))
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
        .contextMenu {
            if section.takesNewWorkspaces {
                Button("New Workspace") {
                    send(.newWorkspace)
                }
            }

            // Also for a Mac whose agent is not reached: trying it again is what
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
            MachineHeader(section: SidebarSection(id: .thisMac), send: { _ in })
        }

        Section {
            Text("Workspace 2")
        } header: {
            MachineHeader(section: SidebarSection(id: .machine("Playground")), send: { _ in })
        }

        Section {
            Text("Workspace 3")
        } header: {
            MachineHeader(
                section: SidebarSection(id: .machine("Attic"), status: .notListed),
                send: { _ in }
            )
        }
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 300)
}
