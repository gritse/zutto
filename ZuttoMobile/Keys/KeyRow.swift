//
//  KeyRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The row above the keyboard: the keys a terminal wants and the iPhone's keyboard has not
/// at hand, in a capsule that scrolls, and beside it the arrows and what puts the keyboard
/// away.
struct KeyRow: View {
    let terminal: TabTerminal

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(RowKey.allCases, id: \.self) { key in
                        RowKeyButton(key: key, terminal: terminal)
                    }
                }
                .padding(.horizontal, 6)
                .glassEffect(in: .capsule)
            }
            .scrollIndicators(.hidden)
            .modifier(EdgeFade())

            HStack(spacing: 0) {
                ArrowPad(terminal: terminal)

                Button { hideKeyboard() } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                }
                .buttonStyle(RowKeyStyle())
                .accessibilityLabel(Text("Hide Keyboard"))
            }
            .padding(.horizontal, 4)
            .glassEffect(in: .capsule)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .disabled(terminal.cover != nil)
    }

    private func hideKeyboard() {
        KeyFeedback.play()
        terminal.isFocused = false
    }
}

#Preview {
    KeyRow(terminal: .preview(holdsControl: true))
}
