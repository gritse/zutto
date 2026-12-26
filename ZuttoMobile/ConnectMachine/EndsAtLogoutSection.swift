//
//  EndsAtLogoutSection.swift
//  Zutto
//

import SwiftUI

/// Said of a machine that ends everything the person runs when they log out, which
/// this app does each time it is left.
struct EndsAtLogoutSection: View {
    var body: some View {
        Section {
            Label("Tabs on this machine end when you log out of it, which can happen when you leave this app.", systemImage: "exclamationmark.triangle")
        }
    }
}

#Preview {
    Form {
        EndsAtLogoutSection()
    }
}
