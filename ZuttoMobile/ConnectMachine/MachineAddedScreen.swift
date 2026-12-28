//
//  MachineAddedScreen.swift
//  Zutto
//

import SwiftUI

/// The end of adding a machine: it is connected and saved. From here the person is done,
/// or adds another one.
struct MachineAddedScreen: View {
    let name: String

    /// Whether its tabs end once this app is left, which the person has to know before they start something there.
    var endsAtLogout = false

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

                if endsAtLogout {
                    VStack(spacing: 0) {
                        Text("Tabs here may close when you leave Zutto.")
                            .foregroundStyle(.secondary)

                        KeepTabsLink(minHeight: 44)
                    }
                    .font(.subheadline)
                    .frame(maxWidth: 480)
                    .padding(.top, 16)
                }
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

#Preview("Ends at logout") {
    MachineAddedScreen(name: "studio.local", endsAtLogout: true, finish: {}, addAnother: {})
}
