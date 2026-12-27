//
//  MachineTroubleButton.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Beside the name of a machine with which something is wrong, or whose host key waits
/// to be confirmed: a tap opens what it is and what can be done about it.
struct MachineTroubleButton: View {
    let trouble: Trouble
    let open: () -> Void

    var body: some View {
        Button { open() } label: {
            ZStack {
                if trouble.kind == .hostKeyUnknown {
                    Image(systemName: "lock.shield")
                        .foregroundStyle(.tint)
                } else {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            .font(.title3)
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .contentShape(.rect)
        }
        .accessibilityLabel(Text(ConnectionNotice(.troubled(trouble)).title))
        .accessibilityHint(Text(trouble.explanation))
    }
}

#Preview {
    VStack {
        MachineTroubleButton(trouble: Trouble(.nothingListens)) {}
        MachineTroubleButton(trouble: Trouble(.hostKeyUnknown)) {}
    }
    .buttonStyle(.plain)
}
