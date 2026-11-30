//
//  FindField.swift
//  Hangar
//

import SwiftUI

/// The field of the find bar: a magnifying glass, the text, and at its trailing edge
/// where the current match is among all matches.
struct FindField: View {
    @Binding var text: String

    /// What the field says about the matches, such as "2 of 14", or `nil` for nothing.
    let summary: String?

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("Find", text: $text)
                .textFieldStyle(.plain)

            if let summary {
                Text(summary)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(.separator)
        }
    }
}

#Preview {
    VStack {
        FindField(text: .constant("error"), summary: "2 of 14")
        FindField(text: .constant("zebra"), summary: "Not found")
        FindField(text: .constant(""), summary: nil)
    }
    .padding()
    .frame(width: 320)
}
