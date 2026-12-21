//
//  OutlineRowLook.swift
//  SidebarOutline
//

import Observation
import SwiftUI

/// How a row is drawn just now, which the view in it follows.
@Observable final class OutlineRowLook {
    var isSelected = false

    /// Whether the selection is drawn in the accent colour: only while the outline has the
    /// keyboard, in the key window.
    var isEmphasized = false

    /// Whether what is dragged lands on this row, which is then drawn in the accent colour.
    var isDropTarget = false

    /// The sidebar's icon size from System Settings.
    var size: SidebarRowSize

    /// Whether the row's text is white on the accent colour.
    var isProminent: Bool {
        isDropTarget || isSelected && isEmphasized
    }

    init(size: SidebarRowSize) {
        self.size = size
    }
}
