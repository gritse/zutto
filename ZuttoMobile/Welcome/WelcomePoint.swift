//
//  WelcomePoint.swift
//  Zutto
//

import SwiftUI

/// One thing Zutto does: a symbol, a title and a sentence, which VoiceOver reads as one.
struct WelcomePoint: View {
    let symbol: String
    let title: LocalizedStringResource
    let text: LocalizedStringResource

    @ScaledMetric(relativeTo: .title2) private var symbolWidth = 40

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)

                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    WelcomePoint(
        symbol: "rectangle.stack",
        title: "All your tabs",
        text: "See the workspaces and tabs of every machine in one place."
    )
    .padding()
}
