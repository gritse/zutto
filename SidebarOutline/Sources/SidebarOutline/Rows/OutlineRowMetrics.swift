//
//  OutlineRowMetrics.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// The measures of a row's label at one of the three icon sizes of System Settings, as a
/// sidebar's `List` has them (macOS 27.2: see `Fidelity/README.md` in the tests).
nonisolated struct OutlineRowMetrics: Equatable {
    /// The width the icons are centred in, whatever their own.
    let iconColumn: CGFloat

    /// From the icons' column to the title.
    let iconSpacing: CGFloat = 4

    /// Above and below the row's own content.
    let verticalPadding: CGFloat = 4

    /// The least height of a row, the paddings with it: AppKit's own height of a row at
    /// this size.
    let leastHeight: CGFloat

    /// How far below the middle of its row a folder's arrow is.
    let arrowOffset: CGFloat

    let textStyle: NSFont.TextStyle

    init(_ size: SidebarRowSize) {
        switch size {
        case .small:
            iconColumn = 22
            leastHeight = 24
            arrowOffset = 0
            textStyle = .subheadline

        case .large:
            iconColumn = 28
            leastHeight = 40
            arrowOffset = 2
            textStyle = .title3

        default:
            iconColumn = 26
            leastHeight = 32
            arrowOffset = 0.5
            textStyle = .body
        }
    }

    /// The system's own font for the style: SwiftUI's `Font` of the same name has lines of
    /// another height.
    var font: NSFont {
        .preferredFont(forTextStyle: textStyle)
    }
}
