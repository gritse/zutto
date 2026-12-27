//
//  SwipeRecognizer.swift
//  Zutto
//

import UIKit

/// A pan that begins only to the side: a movement up or down is a scroll's, which a drag
/// gesture of SwiftUI's would hold up. The system's swipe back to the screen before, which
/// begins anywhere on a screen, waits for it.
final class SwipeRecognizer: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    /// Told how far the finger went, below zero to the left.
    var moved: (CGFloat) -> Void = { _ in }

    /// Told how far it went and how fast it was as it lifted, in points and points a
    /// second. A swipe that was taken away went nowhere.
    var ended: (_ distance: CGFloat, _ speed: CGFloat) -> Void = { _, _ in }

    /// Where a finger has to begin, in the window; `nil`: anywhere on the view.
    var area: CGRect?

    init() {
        super.init(target: nil, action: nil)

        maximumNumberOfTouches = 1
        delegate = self
    }

    func report() {
        let distance = translation(in: view).x

        switch state {
        case .began, .changed: moved(distance)
        case .ended: ended(distance, velocity(in: view).x)
        case .cancelled, .failed: ended(0, 0)
        default: break
        }
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        area?.contains(touch.location(in: nil)) ?? true
    }

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        let speed = velocity(in: view)

        return abs(speed.x) > abs(speed.y)
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        other === stack?.interactiveContentPopGestureRecognizer
    }

    private var stack: UINavigationController? {
        var responder: UIResponder? = view

        while let current = responder, !(current is UINavigationController) {
            responder = current.next
        }

        return responder as? UINavigationController
    }
}
