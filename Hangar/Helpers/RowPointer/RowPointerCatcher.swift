//
//  RowPointerCatcher.swift
//  Hangar
//

import SwiftUI

/// Hosts a `RowPointerView`. SwiftUI's `onHover` stops at the margins a list keeps around a row.
struct RowPointerCatcher: NSViewRepresentable {
    let hover: (Bool) -> Void
    let middleClick: () -> Void

    func makeNSView(context: Context) -> RowPointerView {
        let view = RowPointerView()

        view.hover = hover
        view.middleClick = middleClick

        return view
    }

    func updateNSView(_ view: RowPointerView, context: Context) {
        view.hover = hover
        view.middleClick = middleClick
    }
}

extension View {
    /// Follows the pointer over the list row this view is in. The whole row counts,
    /// margins included.
    ///
    /// - Parameters:
    ///   - hover: Called with `true` when the pointer comes over the row, and with `false`
    ///     when it leaves.
    ///   - middleClick: Called when the row is clicked with the middle mouse button.
    func onRowPointer(hover: @escaping (Bool) -> Void, middleClick: @escaping () -> Void) -> some View {
        background(RowPointerCatcher(hover: hover, middleClick: middleClick))
    }
}
