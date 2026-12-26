//
//  MachineAddedScreen.swift
//  Zutto
//

import SwiftUI

/// The end of adding a machine: it is connected and saved. From here the person is done,
/// or adds another one.
struct MachineAddedScreen: View {
    let name: String
    let finish: () -> Void
    let addAnother: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ConnectedSymbol()
                    .accessibilityHidden(true)

                Text("Connected")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)

                Text(verbatim: name)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectStyle(.hard, for: .bottom)
        .safeAreaBar(edge: .bottom) {
            MachineAddedButtons(finish: finish, addAnother: addAnother)
        }
    }
}

#Preview {
    MachineAddedScreen(name: "studio.local", finish: {}, addAnother: {})
}
