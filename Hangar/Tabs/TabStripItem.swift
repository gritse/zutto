//
//  TabStripItem.swift
//  Hangar
//

import SwiftUI

/// One tab in the strip, styled like a macOS window tab: a centered number, raised above
/// the bar when selected, with a close button at the leading edge while the pointer is over it.
struct TabStripItem: View {
    let number: Int
    let isSelected: Bool

    /// Whether to draw the thin line that separates this tab from the next one.
    let showsDivider: Bool

    let select: () -> Void
    let close: () -> Void

    @State private var isHovered = false

    var body: some View {
        ZStack(alignment: .leading) {
            Text(number, format: .number)
                .monospacedDigit()
                .foregroundStyle(isSelected || isHovered ? .primary : .secondary)
                .frame(maxWidth: .infinity)

            TabCloseButton(action: close)
                .opacity(isHovered ? 1 : 0)
        }
        .padding(.horizontal, 4)
        .frame(height: 24)
        .background {
            // The selected tab is a lighter capsule lifted off the bar by a soft shadow.
            Capsule()
                .fill(Color(nsColor: .controlColor))
                .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                .opacity(isSelected ? 1 : 0)
        }
        .overlay(alignment: .trailing) {
            // Centered in the gap between this tab and the next.
            Rectangle()
                .fill(.separator)
                .frame(width: 1, height: 14)
                .offset(x: 1.5)
                .opacity(showsDivider ? 1 : 0)
        }
        .contentShape(.capsule)
        .onTapGesture(perform: select)
        .onMiddleClick(perform: close)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Close Tab", action: close)
        }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

#Preview {
    HStack(spacing: 2) {
        TabStripItem(number: 1, isSelected: false, showsDivider: true, select: {}, close: {})
        TabStripItem(number: 2, isSelected: false, showsDivider: false, select: {}, close: {})
        TabStripItem(number: 3, isSelected: true, showsDivider: false, select: {}, close: {})
    }
    .padding(2)
    .background(.quinary, in: .capsule)
    .padding()
    .frame(width: 400)
}
