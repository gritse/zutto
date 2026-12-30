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

    /// Leads to where the person can be told when a tab needs them; `nil` where that is on
    /// already, or cannot be turned on.
    var openNotifications: (() -> Void)?

    let finish: () -> Void
    let addAnother: () -> Void

    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // On an iPhone that lies on its side the last lines were under the buttons, and nothing said so.
        let isLow = height == .compact

        ScrollView {
            VStack(spacing: isLow ? 4 : 16) {
                // The largest text needs the room, or the last line stands on the edge of the buttons.
                ConnectedSymbol(size: isLow ? 40 : textSize.isAccessibilitySize ? 56 : 88)
                    .accessibilityHidden(true)

                Text("Connected")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)

                Text(verbatim: name)
                    .font(.title3)
                    .foregroundStyle(.secondary)

                if endsAtLogout {
                    VStack(spacing: 0) {
                        Text("Programs here may end when you leave Zutto.")
                            .foregroundStyle(.secondary)

                        KeepTabsLink(minHeight: 44)
                    }
                    .font(.subheadline)
                    .frame(maxWidth: 480)
                    .padding(.top, isLow ? 4 : 16)
                }

                if let openNotifications {
                    NotificationsLine(open: openNotifications)
                        .padding(.top, endsAtLogout || isLow ? 0 : 16)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.vertical, isLow ? 8 : 24)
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

#Preview("With the way to notifications") {
    MachineAddedScreen(name: "studio.local", openNotifications: {}, finish: {}, addAnother: {})
}
