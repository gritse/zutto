//
//  TabDropTargetModifier.swift
//  Hangar
//

import SwiftUI

/// Makes a workspace's row take tabs dragged from the tab strip, anywhere on the row.
///
/// The sidebar's list handles the drag over the whole row and draws its own highlight of
/// a row a drop would land on: the accent colour, with the label white and semibold, as
/// on a selected row. The row draws nothing of its own.
///
/// This rests on behaviour that is not documented, observed with lldb on macOS 27.2: the
/// list's table takes over the drag for a row whose content has a drop destination, and
/// registers the type only on a list update after the row has rendered. So the modifier
/// works only inside a `List` whose owner updates it again after its rows appear, as
/// `WorkspaceSidebar` does (see its `rowsShown`). Used anywhere else, a drop does nothing.
/// Should a later SwiftUI change this, the drop itself stops working, not only the
/// highlight: re-run the manual cases T-39, T-58 and T-59 after every macOS update.
struct TabDropTargetModifier: ViewModifier {
    /// Whether tabs can be dropped on the row.
    let isEnabled: Bool

    /// Called with the ids of the tabs dropped on the row.
    let drop: ([WorkspaceTab.ID]) -> Void

    func body(content: Content) -> some View {
        content
            .background {
                // No size, on purpose. A drop destination puts a view of its own size over
                // the row, which takes the drag there and shows nothing: over the label and
                // the icon the row was not highlighted. The list's table, which learns from
                // the destination that the row takes the type, handles the drag over the
                // rest of the row itself. With a destination of no size, that is all of it.
                Color.clear
                    .frame(width: 0, height: 0)
                    .tabDropDestinationWhereAvailable(isEnabled: isEnabled, drop: drop)
            }
    }
}

extension View {
    /// Makes a workspace's row take tabs dragged from the tab strip.
    ///
    /// - Parameters:
    ///   - isEnabled: Whether tabs can be dropped on the row.
    ///   - drop: Called with the ids of the dropped tabs.
    func tabDropTarget(isEnabled: Bool, drop: @escaping ([WorkspaceTab.ID]) -> Void) -> some View {
        modifier(TabDropTargetModifier(isEnabled: isEnabled, drop: drop))
    }
}
