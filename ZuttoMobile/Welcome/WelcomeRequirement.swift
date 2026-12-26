//
//  WelcomeRequirement.swift
//  Zutto
//

import SwiftUI

/// What a machine has to have before it can be added.
struct WelcomeRequirement: View {
    var body: some View {
        Text("The machine needs Zutto, or zutto-session on Linux, and SSH turned on.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }
}

#Preview {
    WelcomeRequirement()
        .padding()
}
