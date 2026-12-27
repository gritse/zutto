//
//  RowKeyButton.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A key of the row above the keyboard. A modifier is lit while it is held.
struct RowKeyButton: View {
    let key: RowKey
    let terminal: TabTerminal

    var body: some View {
        let isHeld = key.modifier.map { terminal.heldModifiers.contains($0) } ?? false

        Button { press() } label: {
            ZStack {
                if let symbol = key.symbol {
                    Image(systemName: symbol)
                } else {
                    // One character is as large as the symbols, a word as small as on a key.
                    Text(verbatim: key.text)
                        .font(.system(size: [1: 20, 2: 17][key.text.count] ?? 14, weight: .medium, design: .monospaced))
                }
            }
        }
        .buttonStyle(RowKeyStyle(isLit: isHeld))
        .accessibilityLabel(Text(key.name))
        .accessibilityAddTraits(isHeld ? .isSelected : [])
    }

    private func press() {
        KeyFeedback.play()
        key.press(in: terminal)
    }
}

#Preview {
    HStack {
        RowKeyButton(key: .control, terminal: .preview(holdsControl: true))
        RowKeyButton(key: .tilde, terminal: .preview())
    }
}
