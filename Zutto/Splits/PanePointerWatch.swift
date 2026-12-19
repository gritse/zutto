//
//  PanePointerWatch.swift
//  Zutto
//

import SwiftUI

/// Hosts a `PanePointerView`. SwiftUI's hover says an enter again when a menu closes
/// over a pane whose pointer did not move, which Ghostty's focus-follows-mouse never
/// takes as a move.
struct PanePointerWatch: NSViewRepresentable {
    let moved: () -> Void

    func makeNSView(context: Context) -> PanePointerView {
        let view = PanePointerView()

        view.moved = moved

        return view
    }

    func updateNSView(_ view: PanePointerView, context: Context) {
        view.moved = moved
    }
}

extension View {
    /// Tells when the pointer moves over the view, in the key window, with no button
    /// down.
    func onPointerMoved(_ moved: @escaping () -> Void) -> some View {
        overlay(PanePointerWatch(moved: moved))
    }
}

#Preview {
    Color.gray
        .frame(width: 200, height: 120)
        .onPointerMoved {}
}
