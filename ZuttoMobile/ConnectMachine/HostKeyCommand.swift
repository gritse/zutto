//
//  HostKeyCommand.swift
//  Zutto
//

import SwiftUI

/// How the person finds the fingerprint on the machine itself.
struct HostKeyCommand: View {
    let command: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HostKeyBox(title: "To compare, run this on the machine", text: command)
            CopyButton(title: "Copy Command", text: command)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    HostKeyCommand(command: "ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub")
        .padding()
}
