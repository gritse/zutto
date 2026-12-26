//
//  HostKeyHeader.swift
//  Zutto
//

import SwiftUI

/// The question about a host key, and what follows from the answer.
struct HostKeyHeader: View {
    var body: some View {
        VStack(spacing: 12) {
            ConnectionNoticeSymbol(look: .question)
                .frame(height: 56)
                .accessibilityHidden(true)

            Text("Is This Your Machine?")
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)

            Text("Something answered at this address. Check that the fingerprint is your machine's before Zutto logs in.")
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }
}

#Preview {
    HostKeyHeader()
        .padding()
}
