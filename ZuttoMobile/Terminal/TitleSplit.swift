//
//  TitleSplit.swift
//  Zutto
//

import CoreGraphics

/// How the title's bubble is shared while one tab goes and another comes, as Safari shares
/// its address: the bubble of the one that goes shrinks, the other one grows from the side
/// the tab comes from, and each has its name in the part that is seen.
struct TitleSplit: Equatable {
    static let gap: CGFloat = 8

    /// The widths of the two bubbles; none for one that has no room yet.
    let leaving: CGFloat
    let arriving: CGFloat

    /// - Parameters:
    ///   - width: The room there is for both.
    ///   - progress: The part of the way that is done, to either side.
    init(width: CGFloat, progress: CGFloat) {
        let done = min(abs(progress), 1) * (width + Self.gap)

        leaving = max(0, width - done)
        arriving = max(0, done - Self.gap)
    }

    /// How much of a name is seen in a bubble: none in one that is little more than round.
    static func opacity(in width: CGFloat) -> CGFloat {
        min(1, max(0, (width - 44) / 36))
    }
}
