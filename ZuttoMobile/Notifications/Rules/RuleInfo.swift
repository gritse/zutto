//
//  RuleInfo.swift
//  Zutto
//

#if DEBUG

import SwiftUI

/// What a rule means, in a popover behind an (i).
struct RuleInfo: View {
    let title: LocalizedStringResource
    let explanation: LocalizedStringResource

    @State private var isShown = false

    var body: some View {
        Button("About \(String(localized: title))", systemImage: "info.circle") { isShown = true }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .padding(.vertical, -RuleRowRoom.height)
            .popover(isPresented: $isShown) {
                // The largest text can need more than the screen has.
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView { text }
                }
                .presentationCompactAdaptation(.popover)
            }
    }

    private var text: some View {
        Text(explanation)
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .frame(idealWidth: 280, maxWidth: 320, alignment: .leading)
            .padding()
    }
}

#endif
