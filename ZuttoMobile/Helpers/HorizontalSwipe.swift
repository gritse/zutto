//
//  HorizontalSwipe.swift
//  Zutto
//

import SwiftUI

/// A swipe to the side on a view (`SwipeRecognizer`).
struct HorizontalSwipe: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let moved: (CGFloat) -> Void
    let ended: (_ distance: CGFloat, _ speed: CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> SwipeRecognizer {
        let swipe = SwipeRecognizer()

        updateUIGestureRecognizer(swipe, context: context)

        return swipe
    }

    func updateUIGestureRecognizer(_ swipe: SwipeRecognizer, context: Context) {
        swipe.moved = moved
        swipe.ended = ended

        if swipe.isEnabled != isEnabled {
            swipe.isEnabled = isEnabled
        }
    }

    func handleUIGestureRecognizerAction(_ swipe: SwipeRecognizer, context: Context) {
        swipe.report()
    }
}
