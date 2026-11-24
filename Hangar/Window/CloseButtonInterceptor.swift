//
//  CloseButtonInterceptor.swift
//  Hangar
//

import SwiftUI

/// Hosts a `CloseButtonInterceptorView`. SwiftUI offers no way to ask before a window closes.
struct CloseButtonInterceptor: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> CloseButtonInterceptorView {
        let view = CloseButtonInterceptorView()

        view.action = action

        return view
    }

    func updateNSView(_ view: CloseButtonInterceptorView, context: Context) {
        view.action = action
    }
}

extension View {
    /// Runs `action` when the red close button of the enclosing window is clicked,
    /// instead of closing the window.
    func onWindowCloseButton(perform action: @escaping () -> Void) -> some View {
        background(CloseButtonInterceptor(action: action))
    }
}
