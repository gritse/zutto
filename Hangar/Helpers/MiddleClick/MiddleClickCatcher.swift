//
//  MiddleClickCatcher.swift
//  Hangar
//

import SwiftUI

/// Hosts a `MiddleClickView`. SwiftUI has no gesture for the middle mouse button.
struct MiddleClickCatcher: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> MiddleClickView {
        let view = MiddleClickView()

        view.action = action

        return view
    }

    func updateNSView(_ view: MiddleClickView, context: Context) {
        view.action = action
    }
}

extension View {
    /// Runs `action` when the view is clicked with the middle mouse button.
    func onMiddleClick(perform action: @escaping () -> Void) -> some View {
        overlay(MiddleClickCatcher(action: action))
    }
}
