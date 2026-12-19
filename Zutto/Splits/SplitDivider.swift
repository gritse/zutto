//
//  SplitDivider.swift
//  Zutto
//

import SwiftUI
import ZuttoRelay

/// The line between two panes, which the person drags: a 1-point line in the
/// divider's colour inside a wider clear strip that takes the pointer, as Ghostty's.
/// The ratio follows the pointer in the pane area's coordinates, and is asked of the
/// agent once the drag ends.
struct SplitDivider: View {
    let place: SplitDividerPlace

    /// The pane area's size, in points.
    let area: CGSize

    let color: Color

    let send: (TabsAction) -> Void

    /// The coordinate space of the pane area the drag is measured in.
    static let space = "panes"

    /// How wide the strip that takes the pointer is.
    private static let grip: CGFloat = 7

    var body: some View {
        let isStanding = place.axis == .horizontal
        let node = CGRect(x: place.rect.minX * area.width, y: place.rect.minY * area.height, width: place.rect.width * area.width, height: place.rect.height * area.height)

        ZStack {
            Rectangle()
                .fill(color)
                .frame(width: isStanding ? 1 : node.width, height: isStanding ? node.height : 1)
        }
        .frame(width: isStanding ? Self.grip : node.width, height: isStanding ? node.height : Self.grip)
        .contentShape(.rect)
        .pointerStyle(isStanding ? .columnResize : .rowResize)
        .position(
            x: isStanding ? node.minX + node.width * place.ratio : node.midX,
            y: isStanding ? node.midY : node.minY + node.height * place.ratio
        )
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                .onChanged { drag in
                    let ratio = isStanding ? (drag.location.x - node.minX) / node.width : (drag.location.y - node.minY) / node.height

                    send(.resizeSplit(SplitResize(split: place.split, path: place.path, ratio: ratio)))
                }
                .onEnded { _ in
                    send(.resizeSplitEnded)
                }
        )
        .accessibilityHidden(true)
    }
}

#Preview {
    SplitDivider(
        place: SplitDividerPlace(split: "", path: [], axis: .horizontal, rect: CGRect(x: 0, y: 0, width: 1, height: 1), ratio: 0.5),
        area: CGSize(width: 400, height: 300),
        color: .gray,
        send: { _ in }
    )
    .frame(width: 400, height: 300)
}
