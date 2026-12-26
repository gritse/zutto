//
//  CopyButton.swift
//  Zutto
//

import SwiftUI
import UIKit

/// Copies a text, and says for a moment that it did.
struct CopyButton: View {
    let title: LocalizedStringResource
    let text: String

    @State private var copies = 0
    @State private var hasJustCopied = false

    var body: some View {
        Button { copy() } label: {
            Label {
                Text(hasJustCopied ? "Copied" : title)
            } icon: {
                Image(systemName: hasJustCopied ? "checkmark" : "document.on.document")
            }
            .contentTransition(.symbolEffect(.replace))
        }
        .sensoryFeedback(.success, trigger: copies)
        .task(id: copies) {
            try? await Task.sleep(for: .seconds(2))

            if !Task.isCancelled {
                hasJustCopied = false
            }
        }
    }

    private func copy() {
        UIPasteboard.general.string = text
        hasJustCopied = true
        copies += 1
    }
}

#Preview {
    CopyButton(title: "Copy Key", text: "ecdsa-sha2-nistp256 AAAA Zutto on iPhone")
}
