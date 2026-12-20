//
//  PointerMoveWatch.swift
//  Zutto
//

import SwiftUI

/// Says when the pointer moves over a pane, as Ghostty's `mouseMoved` would: through
/// SwiftUI's continuous hover, but only a second place seen there, another than the
/// one before (`PointerTrack`), so that a place said once, as when a menu closes or the
/// pane moves or is focused under a pointer that rests, is no move. It is always on the
/// pane, so that the pane's content keeps its identity, and says nothing while the pane
/// may not follow the pointer.
struct PointerMoveWatch: ViewModifier {
    /// The pane's room, whose change makes the next place a place said once.
    let frame: CGRect

    /// Whether a move may focus the pane (`ShownPane.followsPointer`).
    let isOn: Bool

    let moved: () -> Void

    @State private var pointer = PointerTrack()

    func body(content: Content) -> some View {
        content
            // The window's coordinates, so that the pane area moving under a pointer
            // that rests (the sidebar, the strip, a note bar, zoom) changes no place.
            .onContinuousHover(coordinateSpace: .global) { phase in
                guard case .active(let location) = phase else {
                    pointer.left()

                    return
                }

                if pointer.moved(to: location), isOn {
                    moved()
                }
            }
            .onChange(of: frame) {
                pointer.left()
            }
            .onChange(of: isOn) {
                pointer.left()
            }
    }
}

#Preview {
    Color.gray
        .frame(width: 200, height: 120)
        .modifier(PointerMoveWatch(frame: .zero, isOn: true) {})
}
