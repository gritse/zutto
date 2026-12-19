//
//  SplitDivider.swift
//  Zutto
//

import SwiftUI

/// The line between two panes, which the person drags: a 1-point line in the
/// divider's colour inside a wider clear strip that takes the pointer, as Ghostty's.
/// The ratio follows the pointer in the pane area's coordinates.
struct SplitDivider: View {
    let place: SplitDividerPlace

    /// The pane area's size, in points.
    let area: CGSize

    let color: Color

    /// Called with each ratio the drag asks for, and once it ends.
    let resize: (Double) -> Void
    let ended: () -> Void

    /// The coordinate space of the pane area the drag is measured in.
    static let space = "panes"

    /// How wide the strip that takes the pointer is.
    private static let grip: CGFloat = 7

    var body: some View {
        let size = place.size(in: area, grip: Self.grip)
        let length = place.length(in: area)
        let center = place.center(in: area)

        Rectangle()
            .fill(color)
            .frame(width: place.isStanding ? 1 : length, height: place.isStanding ? length : 1)
            .frame(width: size.width, height: size.height)
            .contentShape(.rect)
            .pointerStyle(place.isStanding ? .columnResize : .rowResize)
            .position(center)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                    .onChanged { resize(place.ratio(at: $0.location, in: area)) }
                    .onEnded { _ in ended() }
            )
            .accessibilityHidden(true)
    }
}

#Preview {
    SplitDivider(
        place: .sample,
        area: CGSize(width: 400, height: 300),
        color: .gray,
        resize: { _ in },
        ended: {}
    )
    .frame(width: 400, height: 300)
}
