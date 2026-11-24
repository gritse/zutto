//
//  CloseButtonInterceptor.swift
//  Hangar
//

import SwiftUI

/// Hosts a `CloseButtonInterceptorView`. SwiftUI offers no way to ask before a window closes.
struct CloseButtonInterceptor: NSViewRepresentable {
    let action: () -> Void
    let windowChanged: (NSWindow?) -> Void

    func makeNSView(context: Context) -> CloseButtonInterceptorView {
        let view = CloseButtonInterceptorView()

        view.action = action
        view.windowChanged = windowChanged

        return view
    }

    func updateNSView(_ view: CloseButtonInterceptorView, context: Context) {
        view.action = action
        view.windowChanged = windowChanged
    }
}

extension View {
    /// Runs `action` when the red close button of the enclosing window is clicked,
    /// instead of closing the window.
    ///
    /// - Parameter windowChanged: Called with the enclosing window once the view is in one.
    ///   Close that window directly to go through with the close: SwiftUI's `dismiss`
    ///   closes an alert instead while one is showing.
    func onWindowCloseButton(
        perform action: @escaping () -> Void,
        windowChanged: @escaping (NSWindow?) -> Void
    ) -> some View {
        background(CloseButtonInterceptor(action: action, windowChanged: windowChanged))
    }
}
