//
//  MachineHeader.swift
//  Zutto
//

import SwiftUI

/// The header of one group of the sidebar: the machine's name, and a warning beside it
/// when the list of machines does not have the machine or its agent was not reached, or
/// its sessions end at logout, or a small spinner while its agent is connected to. Its
/// menu is `MachineHeaderMenu`, and the buttons on it `SidebarHeaderActions`.
struct MachineHeader: View {
    let section: SidebarSection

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
    }
}

#Preview {
    VStack {
        MachineHeader(section: SidebarSection(id: .thisMac))
        MachineHeader(section: SidebarSection(id: .machine("Playground"), status: .connecting))
    }
    .padding()
    .frame(width: 220)
}
