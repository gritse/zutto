//
//  NotificationsLine.swift
//  Zutto
//

import SwiftUI

/// Tells whoever added a machine that it can tell this phone when a tab needs them, once and
/// quietly, and leads to where that is turned on.
struct NotificationsLine: View {
    let open: () -> Void

    var body: some View {
        Button {
            open()
        } label: {
            Text("Notifications: get told when a tab needs you")
                .multilineTextAlignment(.center)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .font(.subheadline)
        .frame(maxWidth: 480)
    }
}

#Preview {
    NotificationsLine {}
}
