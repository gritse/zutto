//
//  EndsAtLogoutSection.swift
//  Zutto
//

import SwiftUI

/// Said of a machine that ends everything the person runs when they log out, which
/// this app does each time it is left.
struct EndsAtLogoutSection: View {
    static let title: LocalizedStringResource = "Tabs may close when you leave Zutto"
    static let explanation: LocalizedStringResource = "This machine ends them when you log out."

    var body: some View {
        Section {
            // The sign stands beside the first line, however many there are.
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.title)

                    Text(Self.explanation)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)

            KeepTabsLink()
        }
    }
}

#Preview {
    Form {
        EndsAtLogoutSection()
    }
}
