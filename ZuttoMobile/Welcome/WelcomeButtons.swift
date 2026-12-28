//
//  WelcomeButtons.swift
//  Zutto
//

import SwiftUI

/// What can be done while there is no machine: to add one, or to see first what the app does.
struct WelcomeButtons: View {
    let addMachine: () -> Void
    let tryDemo: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            AddMachineButton(add: addMachine)

            Button("Try the Demo") { tryDemo() }
                .buttonStyle(.borderless)
                .controlSize(.large)
                .padding(.bottom, 12)
        }
    }
}

#Preview {
    WelcomeButtons(addMachine: {}, tryDemo: {})
}
