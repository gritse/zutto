//
//  ChooseDirectoryButton.swift
//  Zutto
//

import SwiftUI

/// The menu item that asks for a directory on this Mac to start a workspace in.
struct ChooseDirectoryButton: View {
    /// Whether the person can be asked now.
    let isEnabled: Bool

    let choose: () -> Void

    var body: some View {
        Button("Choose Directory on This Mac…", action: choose)
            .disabled(!isEnabled)
    }
}

#Preview {
    Menu("New Workspace") {
        ChooseDirectoryButton(isEnabled: true) {}
    }
    .padding()
}
