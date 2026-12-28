//
//  MachineTroubleButton.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Beside the name of a machine with which something is wrong, or whose host key waits
/// to be confirmed: a tap opens what it is and what can be done about it.
struct MachineTroubleButton: View {
    /// What is wrong; `nil`: only that its tabs end when the person logs out there.
    let trouble: Trouble?

    let open: () -> Void

    var body: some View {
        Button { open() } label: {
            ZStack {
                if trouble?.kind == .hostKeyUnknown {
                    Image(systemName: "lock.shield")
                        .foregroundStyle(.tint)
                } else {
                    // Not filled where nothing is wrong yet, and the person is only to know it.
                    Image(systemName: trouble == nil ? "exclamationmark.triangle" : "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            .font(.title3)
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .contentShape(.rect)
        }
        .accessibilityLabel(trouble.map { Text(ConnectionNotice(.troubled($0)).title) } ?? Text("Tabs End at Logout"))
        .accessibilityHint(Text(trouble?.explanation ?? EndsAtLogoutSection.explanation))
    }
}

#Preview {
    VStack {
        MachineTroubleButton(trouble: Trouble(.nothingListens)) {}
        MachineTroubleButton(trouble: Trouble(.hostKeyUnknown)) {}
        MachineTroubleButton(trouble: nil) {}
    }
    .buttonStyle(.plain)
}
