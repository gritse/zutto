//
//  RowPointerCatcher.swift
//  Hangar
//

import SwiftUI

/// Hosts a `RowPointerView`. A SwiftUI gesture stops at the margins a list keeps around a row.
struct RowPointerCatcher: NSViewRepresentable {
    let middleClick: () -> Void

    func makeNSView(context: Context) -> RowPointerView {
        let view = RowPointerView()

        view.middleClick = middleClick

        return view
    }

    func updateNSView(_ view: RowPointerView, context: Context) {
        view.middleClick = middleClick
    }
}

extension View {
    /// Calls `action` when the list row this view is in is clicked with the middle mouse
    /// button. The whole row counts, margins included.
    func onRowMiddleClick(perform action: @escaping () -> Void) -> some View {
        background(RowPointerCatcher(middleClick: action))
    }
}
