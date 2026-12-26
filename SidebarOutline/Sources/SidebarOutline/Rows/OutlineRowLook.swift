//
//  OutlineRowLook.swift
//  SidebarOutline
//

import Observation
import SwiftUI

/// How a row is drawn just now, which the view in it follows.
@Observable final class OutlineRowLook {
    var isSelected = false

    /// Whether the selection is drawn in the accent colour. The outline never has the
    /// keyboard, but VoiceOver and Full Keyboard Access give it to a folder's arrow.
    var isEmphasized = false

    /// Whether what is dragged lands on this row, which is then drawn in the accent colour.
    var isDropTarget = false

    /// Whether the row's buttons show, in a header beside its arrow.
    var showsActions = false

    /// Where the icon of the row's label is in the row, once it has been laid out.
    @ObservationIgnored var iconFrame: CGRect? {
        didSet { iconMoved() }
    }

    /// Called when the icon has another place in the row.
    @ObservationIgnored var iconMoved: () -> Void = {}

    /// The sidebar's icon size from System Settings.
    var size: SidebarRowSize

    /// How many pixels a point has where the outline is shown. The row is told, as its
    /// view is asked for its height also while it is in no window, where SwiftUI takes a
    /// point for a pixel and rounds to other heights.
    var displayScale: CGFloat

    /// Whether the row's text is white on the accent colour.
    var isProminent: Bool {
        isDropTarget || isSelected && isEmphasized
    }

    init(size: SidebarRowSize, displayScale: CGFloat = 2) {
        self.size = size
        self.displayScale = displayScale
    }
}
