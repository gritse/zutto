//
//  OutlineHeaderArrow.swift
//  SidebarOutline
//

import SwiftUI

/// The arrow at the end of a group's header, which collapses and expands the group. It is
/// the outline's own, drawn as the one of a sidebar's `List`: it points down while the
/// group is expanded, and to the side while it is collapsed.
struct OutlineHeaderArrow: View {
    /// The width the arrow is centred in, as in a sidebar's `List` (see `Fidelity/README.md`
    /// in the tests).
    static let width: CGFloat = 15

    let isExpanded: Bool
    let toggle: () -> Void

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        Button(action: toggle) {
            Image(systemName: "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .rotationEffect(isExpanded ? .zero : sideways)
                .frame(width: Self.width)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(OutlineHeaderArrowStyle())
        // VoiceOver collapses and expands the group by pressing the header itself.
        .accessibilityHidden(true)
    }

    /// Toward the end of the row.
    private var sideways: Angle {
        .degrees(layoutDirection == .rightToLeft ? 90 : -90)
    }
}

#Preview {
    HStack(spacing: 20) {
        OutlineHeaderArrow(isExpanded: true) {}
        OutlineHeaderArrow(isExpanded: false) {}
    }
    .frame(height: 16)
    .padding()
}
