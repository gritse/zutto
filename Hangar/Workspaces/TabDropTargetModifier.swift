//
//  TabDropTargetModifier.swift
//  Hangar
//

import SwiftUI

/// Makes a workspace's row take tabs dragged from the tab strip, and shows the whole row
/// highlighted while one is over it.
///
/// The row stops showing it once the tab is dropped, and once it may no longer take tabs,
/// without waiting for the drag to say so: a drop that makes this workspace the one the
/// window shows turns its drop destination off in the same moment, and the destination
/// is then told nothing more.
struct TabDropTargetModifier: ViewModifier {
    /// Whether tabs can be dropped on the row.
    let isEnabled: Bool

    /// Called with the ids of the tabs dropped on the row.
    let drop: ([WorkspaceTab.ID]) -> Void

    /// Whether a dragged tab is over the row, as its drop destination tells.
    @State private var isTabOver = false

    func body(content: Content) -> some View {
        content
            .modifier(TabDropHighlightModifier(isOn: isEnabled && isTabOver))
            .tabDropDestinationWhereAvailable(isEnabled: isEnabled, isTargeted: $isTabOver) { tabs in
                isTabOver = false
                drop(tabs)
            }
            .onChange(of: isEnabled) { _, isEnabled in
                if !isEnabled {
                    isTabOver = false
                }
            }
    }
}

extension View {
    /// Makes a workspace's row take tabs dragged from the tab strip, and highlights it
    /// while one is over it.
    ///
    /// - Parameters:
    ///   - isEnabled: Whether tabs can be dropped on the row.
    ///   - drop: Called with the ids of the dropped tabs.
    func tabDropTarget(isEnabled: Bool, drop: @escaping ([WorkspaceTab.ID]) -> Void) -> some View {
        modifier(TabDropTargetModifier(isEnabled: isEnabled, drop: drop))
    }
}
