//
//  WindowCloseGuardHost.swift
//  Hangar
//

import SwiftUI

/// Hosts a `WindowCloseGuardView`. SwiftUI offers no way to ask before a window closes.
struct WindowCloseGuardHost: NSViewRepresentable {
    let shouldClose: () -> Bool

    func makeNSView(context: Context) -> WindowCloseGuardView {
        let view = WindowCloseGuardView()

        view.shouldClose = shouldClose

        return view
    }

    func updateNSView(_ view: WindowCloseGuardView, context: Context) {
        view.shouldClose = shouldClose
    }
}

extension View {
    /// Asks `shouldClose` before the enclosing window closes, whatever closes it: its red
    /// button, a script, or another app. Returning `false` keeps the window open.
    func onWindowShouldClose(_ shouldClose: @escaping () -> Bool) -> some View {
        background(WindowCloseGuardHost(shouldClose: shouldClose))
    }
}

#Preview {
    Text("The window asks before it closes")
        .padding()
        .onWindowShouldClose { false }
}
