//
//  AttentionMark.swift
//  Hangar
//

import SwiftUI

/// The mark on a tab, or on a workspace, that asks for attention. Its symbol and color
/// say why.
struct AttentionMark: View {
    let attention: Attention

    var body: some View {
        Image(systemName: attention.symbolName)
            .foregroundStyle(attention.color)
            .accessibilityLabel(Text(attention.label))
    }
}

#Preview {
    HStack {
        AttentionMark(attention: .finished)
        AttentionMark(attention: .failed)
        AttentionMark(attention: .needsInput)
    }
    .padding()
}
