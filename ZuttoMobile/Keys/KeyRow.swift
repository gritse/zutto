//
//  KeyRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The row above the keyboard: the keys a terminal wants and the iPhone's keyboard has not
/// at hand, in a capsule that scrolls, before it what opens the field for a message, and
/// behind it the arrows and what puts the keyboard away. The keys are greyed out while what
/// is typed is refused, also for the moment in which nothing covers the terminal yet. The
/// keyboard can be put away at any time.
struct KeyRow: View {
    /// How high it is, and the field for a message in its place while that has one line: so
    /// the terminal keeps its size when one takes the other's place.
    static let height: CGFloat = 56

    let terminal: TabTerminal
    let write: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button { startWriting() } label: {
                Image(systemName: "square.and.pencil")
            }
            .buttonStyle(RowKeyStyle())
            .glassEffect(in: .circle)
            .disabled(terminal.cover != nil)
            .accessibilityLabel(Text("Write a Message"))

            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(RowKey.allCases, id: \.self) { key in
                        RowKeyButton(key: key, terminal: terminal)
                    }
                }
                .padding(.horizontal, 6)
                // Behind the keys and not around them: under a mask that fades (`EdgeFade`) the
                // system draws what is in glass in full, a key that is off or pressed too.
                .background { Color.clear.glassEffect(in: .capsule) }
            }
            .scrollIndicators(.hidden)
            .modifier(EdgeFade())

            HStack(spacing: 0) {
                ArrowPad(terminal: terminal)
                    .disabled(!terminal.takesInput)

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
        .frame(height: Self.height)
    }

    private func startWriting() {
        KeyFeedback.play()
        write()
    }

    private func hideKeyboard() {
        KeyFeedback.play()
        terminal.isFocused = false
    }
}

#Preview {
    KeyRow(terminal: .preview(holdsControl: true)) {}
}
