//
//  TabCloseButton.swift
//  Hangar
//

import SwiftUI

/// The round close button of a tab. The whole circle is clickable and lights up under the pointer.
struct TabCloseButton: View {
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Label("Close Tab", systemImage: "xmark")
                .labelStyle(.iconOnly)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(isHovered ? .primary : .secondary)
                .frame(width: 16, height: 16)
                .background(isHovered ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.clear), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Close Tab")
    }
}

#Preview {
    TabCloseButton(action: {})
        .padding()
}
