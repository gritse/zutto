//
//  PhoneKeyLine.swift
//  Zutto
//

import SwiftUI

/// The key's line, cut in the middle: it is there to be recognised, and is copied or
/// shared whole. VoiceOver says what it is and does not spell it.
struct PhoneKeyLine: View {
    let line: String

    var body: some View {
        Text(verbatim: line)
            .font(.footnote.monospaced())
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .accessibilityLabel("Public key")
    }
}

#Preview {
    PhoneKeyLine(line: "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAA Zutto on iPhone")
        .padding()
}
