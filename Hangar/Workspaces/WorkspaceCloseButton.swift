//
//  WorkspaceCloseButton.swift
//  Hangar
//

import SwiftUI

/// The "×" at the trailing edge of a workspace's row in the sidebar. It lights up under
/// the pointer.
struct WorkspaceCloseButton: View {
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Label("Close Workspace", systemImage: "xmark")
                .labelStyle(.iconOnly)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(isHovered ? .primary : .secondary)
                .frame(width: 18, height: 18)
                .background(isHovered ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.clear), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Close Workspace")
    }
}

#Preview {
    WorkspaceCloseButton(action: {})
        .padding()
}
