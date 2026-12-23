//
//  ListedMachineRow.swift
//  Zutto
//

import SwiftUI

/// One machine of the Machines pane: whether it is in use, what it is, how it stands, and
/// what is wrong with it.
struct ListedMachineRow: View {
    let listed: ListedMachine
    @Binding var isOn: Bool

    let send: (ListedMachineAction) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Toggle("Use \(listed.machine.name)", isOn: $isOn)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help("Off: Zutto does not connect to it, and its group leaves the sidebar. Its sessions keep running.")

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(listed.machine.name)
                            .accessibilityActions { moves }

                        Text(listed.place)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    standing

                    Button("Edit…") {
                        send(.edit)
                    }
                    .accessibilityLabel("Edit \(listed.machine.name)…")
                }

                if let warning = listed.warning {
                    Label {
                        Text(ReleasePage.linked(warning))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(.yellow)
                    }
                    .font(.callout)
                }

                if listed.offersConnecting {
                    connecting
                }
            }
        }
        .padding(.vertical, 4)
        // Else the line under a row begins at its last text.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }

    private var standing: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 4) {
                if listed.isConnecting {
                    ProgressView()
                        .controlSize(.mini)
                }

                Text(listed.standing)
            }

            if let version = listed.version {
                Text("Agent \(version)")
                    .font(.callout)
            }
        }
        .foregroundStyle(.secondary)
    }

    private var connecting: some View {
        HStack {
            Button("Reconnect") {
                send(.reconnect)
            }

            Button("Log In…") {
                send(.logIn)
            }
            .disabled(listed.header.logInUnavailable != nil)

            if let reason = listed.header.logInUnavailable {
                Text(reason)
                    .foregroundStyle(.secondary)
            }
        }
        .controlSize(.small)
        .font(.callout)
    }

    // Declared in the reverse of the order VoiceOver lists them in (`FolderAccessibilityActions`).
    @ViewBuilder private var moves: some View {
        if listed.canMoveDown {
            Button("Move Down") {
                send(.moveDown)
            }
        }

        if listed.canMoveUp {
            Button("Move Up") {
                send(.moveUp)
            }
        }
    }
}

#Preview {
    List {
        ListedMachineRow(
            listed: ListedMachine(machine: .sampleMac(), header: SidebarSection(id: .machine("Work")), version: "0.1.7 (11)"),
            isOn: .constant(true),
            send: { _ in }
        )

        ListedMachineRow(
            listed: ListedMachine(machine: .sample(), header: SidebarSection(id: .machine("Playground"), status: .agentUnreachable(.tooOld))),
            isOn: .constant(true),
            send: { _ in }
        )
    }
    .frame(width: 640, height: 240)
}
