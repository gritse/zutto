//
//  DefaultHeader.swift
//  Zutto
//

import SwiftUI

/// A section's title, with a button that gives back what a workspace has by itself.
struct DefaultHeader: View {
    let title: LocalizedStringResource
    let isDefault: Bool
    let reset: () -> Void

    var body: some View {
        HStack {
            Text(title)

            Spacer()

            Button("Default") { reset() }
                .font(.subheadline)
                .disabled(isDefault)
        }
        .textCase(nil)
    }
}

#Preview {
    DefaultHeader(title: "Color", isDefault: false) {}
        .padding()
}
