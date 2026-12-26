//
//  MachineRowSymbol.swift
//  Zutto
//

import SwiftUI

/// Where a machine's connection stands, as small as a row has room for.
struct MachineRowSymbol: View {
    let look: ConnectionNotice.Look

    var body: some View {
        switch look {
        case .waiting:
            ProgressView()

        case .done:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)

        case .question:
            Image(systemName: "lock.shield")
                .foregroundStyle(.tint)

        case .problem:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }
}

#Preview {
    MachineRowSymbol(look: .problem)
}
