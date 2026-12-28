//
//  EndsAtLogoutSection.swift
//  Zutto
//

import SwiftUI

/// Said of a machine that ends everything the person runs when they log out, which
/// this app does each time it is left.
struct EndsAtLogoutSection: View {
    static let explanation: LocalizedStringResource = "Tabs on this machine end when you log out of it, which can happen when you leave this app. Zutto's README says how to keep them, in “Keeping sessions after logout, and starting at boot”."

    var body: some View {
        Section {
            Label { Text(Self.explanation) } icon: { Image(systemName: "exclamationmark.triangle") }
        }
    }
}

#Preview {
    Form {
        EndsAtLogoutSection()
    }
}
