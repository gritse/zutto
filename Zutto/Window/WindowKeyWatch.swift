//
//  WindowKeyWatch.swift
//  Zutto
//

import SwiftUI

/// Hosts a `WindowKeyWatchView`. SwiftUI says whether a window is key only through
/// `controlActiveState`, whose `.key` is deprecated.
struct WindowKeyWatch: NSViewRepresentable {
    let keyChanged: (Bool) -> Void
    let minimized: (Bool) -> Void

    func makeNSView(context: Context) -> WindowKeyWatchView {
        let view = WindowKeyWatchView()

        view.keyChanged = keyChanged
        view.minimized = minimized

        return view
    }

    func updateNSView(_ view: WindowKeyWatchView, context: Context) {
        view.keyChanged = keyChanged
        view.minimized = minimized
    }
}

extension View {
    /// Tells whether the enclosing window is the key window, at once and whenever that
    /// changes, and when it goes to the Dock or comes back from it.
    func onWindowKeyChange(_ keyChanged: @escaping (Bool) -> Void, minimized: @escaping (Bool) -> Void = { _ in }) -> some View {
        background(WindowKeyWatch(keyChanged: keyChanged, minimized: minimized))
    }
}

#Preview {
    Text("Says whether the window is key")
        .padding()
        .onWindowKeyChange { _ in }
}
