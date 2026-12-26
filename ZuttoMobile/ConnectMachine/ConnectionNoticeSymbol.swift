//
//  ConnectionNoticeSymbol.swift
//  Zutto
//

import SwiftUI

/// The notice's symbol, or a spinner while something is under way.
struct ConnectionNoticeSymbol: View {
    let look: ConnectionNotice.Look

    var body: some View {
        switch look {
        case .waiting:
            ProgressView()
                .controlSize(.extraLarge)

        case .done:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)

        case .question:
            Image(systemName: "lock.shield")
                .font(.system(size: 48))
                .foregroundStyle(.tint)

        case .problem:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.orange)
        }
    }
}

#Preview {
    HStack(spacing: 24) {
        ConnectionNoticeSymbol(look: .waiting)
        ConnectionNoticeSymbol(look: .done)
        ConnectionNoticeSymbol(look: .question)
        ConnectionNoticeSymbol(look: .problem)
    }
}
