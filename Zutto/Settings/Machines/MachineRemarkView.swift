//
//  MachineRemarkView.swift
//  Zutto
//

import SwiftUI

/// The whole of what is wrong with a machine, and what can be done about it from here.
struct MachineRemarkView: View {
    let listed: ListedMachine
    let remark: MachineRemark

    let send: (ListedMachineAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(remark.title(of: listed.machine.name))
                .font(.headline)

            if let warning = listed.linkedWarning {
                Text(warning)
                    .textSelection(.enabled)
            }

            if listed.needsConnecting {
                HStack {
                    Button("Reconnect") {
                        send(.reconnect)
                    }

                    if remark.offersLogIn {
                        Button("Log In…") {
                            send(.logIn)
                        }
                        .disabled(listed.header.logInUnavailable != nil)
                    }
                }

                if remark.offersLogIn, let reason = listed.header.logInUnavailable {
                    Text(reason)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    MachineRemarkView(
        listed: ListedMachine(machine: .sample(), header: SidebarSection(id: .machine("Playground"), status: .agentUnreachable(.tooOld))),
        remark: .updateNeeded,
        send: { _ in }
    )
    .frame(width: 340)
    .padding()
}
