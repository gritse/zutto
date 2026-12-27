//
//  PageFlight.swift
//  Zutto
//

import SwiftUI

/// A page as large as the screen, or shrunk into its card's picture. It is only drawn smaller: its
/// size stays, so a terminal in it keeps its rows and columns.
struct PageFlight: ViewModifier {
    let isShrunk: Bool

    /// The place of the card's picture; `nil` for one that is not there yet, as a new tab's.
    let card: CGRect?

    @State private var size = CGSize.zero

    func body(content: Content) -> some View {
        let place = isShrunk ? card ?? middle : CGRect(origin: .zero, size: size)
        let scale = size.width > 0 ? place.width / size.width : 1

        content
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .clipShape(.rect(cornerRadius: isShrunk ? (TabCard.cornerRadius - TabCard.margin) / max(scale, 0.1) : 0))
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: place.minX, y: place.minY)
    }

    private var middle: CGRect {
        CGRect(origin: .zero, size: size).insetBy(dx: size.width / 4, dy: size.height / 4)
    }
}
