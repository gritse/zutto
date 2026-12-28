//
//  NoticePlace.swift
//  Zutto
//

import SwiftUI

/// Puts a notice into the middle of the terminal, and higher only where the field for a message would lie over it.
nonisolated struct NoticePlace: Layout {
    /// How much of the terminal the field covers at its bottom.
    let covered: CGFloat

    /// Where the middle of a notice is, from the terminal's top.
    static func middle(of height: CGFloat, in whole: CGFloat, covered: CGFloat) -> CGFloat {
        min(whole / 2, whole - covered - height / 2)
    }

    /// Whether not even the last part of the notice has room over the field: its button, which the field takes in then,
    /// or the title of one without a button.
    ///
    /// - Parameters:
    ///   - part: The part's height, or 0 while it is not known.
    ///   - height: The terminal's.
    static func isFull(for part: CGFloat, in height: CGFloat, covered: CGFloat) -> Bool {
        part > 0 && height > 0
            && !hasRoom(for: NoticeLayout.height(of: part) + 2 * TerminalNoticeView.margin.height, in: height, covered: covered)
    }

    static func hasRoom(for part: CGFloat, in height: CGFloat, covered: CGFloat) -> Bool {
        part <= height - covered
    }

    /// How far a notice's title is from the terminal's top, to stand in the middle between the bar's buttons and the
    /// field: the terminal begins a little below the buttons.
    static func titleTop(for title: CGFloat, in height: CGFloat, covered: CGFloat) -> CGFloat {
        max((height - covered - belowBar - title) / 2, 0)
    }

    /// How far the title goes from the terminal's middle to stand under the tab's name, and no further than to the
    /// terminal's edge.
    static func titleShift(by shift: CGFloat, title: CGFloat, in width: CGFloat) -> CGFloat {
        let most = max((width - title) / 2, 0)

        return min(max(shift, -most), most)
    }

    private static let belowBar: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let room = ProposedViewSize(width: bounds.width, height: max(bounds.height - covered, 0))

        for subview in subviews {
            let height = subview.sizeThatFits(room).height

            subview.place(
                at: CGPoint(x: bounds.midX, y: bounds.minY + Self.middle(of: height, in: bounds.height, covered: covered)),
                anchor: .center,
                proposal: room
            )
        }
    }
}
