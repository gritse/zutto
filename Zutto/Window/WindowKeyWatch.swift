//
//  WindowKeyWatch.swift
//  Zutto
//

import SwiftUI

/// Hosts a `WindowKeyWatchView`. SwiftUI says whether a window is key only through
/// `controlActiveState`, which a popover of the window leaves as it was.
struct WindowKeyWatch: NSViewRepresentable {
    let keyChanged: (Bool) -> Void

    func makeNSView(context: Context) -> WindowKeyWatchView {
        let view = WindowKeyWatchView()

        view.keyChanged = keyChanged

        return view
    }

    func updateNSView(_ view: WindowKeyWatchView, context: Context) {
        view.keyChanged = keyChanged
    }
}

extension View {
    /// Tells whether the enclosing window is the key window, at once and whenever that
    /// changes.
    func onWindowKeyChange(_ keyChanged: @escaping (Bool) -> Void) -> some View {
        background(WindowKeyWatch(keyChanged: keyChanged))
    }
}

#Preview {
    Text("Says whether the window is key")
        .padding()
        .onWindowKeyChange { _ in }
}
