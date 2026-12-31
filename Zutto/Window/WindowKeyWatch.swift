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
    let covered: (Bool) -> Void

    func makeNSView(context: Context) -> WindowKeyWatchView {
        let view = WindowKeyWatchView()

        view.keyChanged = keyChanged
        view.minimized = minimized
        view.covered = covered

        return view
    }

    func updateNSView(_ view: WindowKeyWatchView, context: Context) {
        view.keyChanged = keyChanged
        view.minimized = minimized
        view.covered = covered
    }
}

extension View {
    /// Tells whether the enclosing window is the key window, at once and whenever that
    /// changes, when it goes to the Dock or comes back from it, and whether nothing of it can
    /// be seen.
    func onWindowKeyChange(
        _ keyChanged: @escaping (Bool) -> Void,
        minimized: @escaping (Bool) -> Void = { _ in },
        covered: @escaping (Bool) -> Void = { _ in }
    ) -> some View {
        background(WindowKeyWatch(keyChanged: keyChanged, minimized: minimized, covered: covered))
    }
}

#Preview {
    Text("Says whether the window is key")
        .padding()
        .onWindowKeyChange { _ in }
}
