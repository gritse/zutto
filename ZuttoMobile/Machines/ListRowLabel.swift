//
//  ListRowLabel.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// How a row of the list looks: an icon, a name and what a program there does. VoiceOver reads it as one.
struct ListRowLabel: View {
    @Environment(\.isReached) private var isReached
    @Environment(\.colorSchemeContrast) private var contrast

    let title: String
    let icon: ListRowIcon
    let signal: TabSignal?

    var body: some View {
        HStack(spacing: 12) {
            ListRowIconView(icon: icon)

            Text(verbatim: title)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let signal {
                SignalSymbol(signal: signal)
            }
        }
        // Greyed out, and still to be read by who asks the system for more contrast.
        .opacity(isReached ? 1 : contrast == .increased ? 0.7 : 0.4)
        .animation(.default, value: isReached)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    List {
        ListRowLabel(title: "Storefront", icon: .symbol("cart", .blue), signal: .needsYou)
        ListRowLabel(title: "Refactoring", icon: .claude(ClaudeLogo.clay), signal: .working)
        ListRowLabel(title: "Clients", icon: .folder, signal: nil)
    }
}
