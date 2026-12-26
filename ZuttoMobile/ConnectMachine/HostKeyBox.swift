//
//  HostKeyBox.swift
//  Zutto
//

import SwiftUI

/// A text to compare, or to run on the machine, under what it is.
struct HostKeyBox: View {
    let title: LocalizedStringResource
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            ExactText(text: text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(.fill.tertiary, in: .rect(cornerRadius: 16, style: .continuous))
        }
    }
}

#Preview {
    HostKeyBox(title: "ED25519 fingerprint", text: "SHA256:uNiVztksCsDhcc0u9e8BgrJXVGDzHhLJfDNSiqkSVbA")
        .padding()
}
