//
//  RowKeyButton.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A key of the row above the keyboard. A modifier is lit while it is held, and a key that
/// would be refused now is greyed out.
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
        .disabled(!terminal.takesInput)
        .accessibilityLabel(Text(key.name))
        .accessibilityAddTraits(isHeld ? .isSelected : [])
    }

    private func press() {
        if key.press(in: terminal) {
            KeyFeedback.play()
        }
    }
}

#Preview {
    HStack {
        RowKeyButton(key: .control, terminal: .preview(holdsControl: true))
        RowKeyButton(key: .tilde, terminal: .preview())
    }
}
