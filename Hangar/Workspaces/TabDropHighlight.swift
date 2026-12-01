//
//  TabDropHighlight.swift
//  Hangar
//

import SwiftUI

/// What a workspace's row shows behind what it shows while a dragged tab is over it: the
/// accent colour, out to where the sidebar's own highlight of a row reaches.
///
/// The sidebar draws such a highlight itself only while the pointer is over the margins
/// of the row. Over what the row shows, its icon, its label and the room after them, the
/// row's drop destination has the drag and the sidebar draws nothing, so the row draws
/// this one. The sidebar ignores a list row background, which would be the plain way.
struct TabDropHighlight: View {
    /// How far the sidebar's highlight of a row reaches past what the row shows: at
    /// either end, and above and below. Measured against the sidebar's own on macOS 27.
    private static let horizontalOutset: CGFloat = 6
    private static let verticalOutset: CGFloat = 4

    private static let cornerRadius: CGFloat = 8

    var body: some View {
        RoundedRectangle(cornerRadius: Self.cornerRadius)
            .fill(.tint)
            .padding(.horizontal, -Self.horizontalOutset)
            .padding(.vertical, -Self.verticalOutset)
    }
}

#Preview {
    Label("Build server", systemImage: "terminal")
        .frame(width: 200, alignment: .leading)
        .padding(.vertical, 3)
        .background {
            TabDropHighlight()
        }
        .foregroundStyle(.white)
        .padding()
}
