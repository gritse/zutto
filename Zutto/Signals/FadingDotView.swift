//
//  FadingDotView.swift
//  Zutto
//

import SwiftUI

/// A signal's symbol that fades out and in for as long as it is in a window. Core
/// Animation does that outside the app, which has nothing to draw meanwhile: an animation
/// of SwiftUI's, a symbol effect too, has the whole window laid out and drawn again for
/// each frame.
///
/// The symbol is SwiftUI's own, so that it has the pixels of a dot that stands still: AppKit
/// puts the same symbol one pixel higher.
final class FadingDotView: NSHostingView<SignalSymbol> {
    /// How much of the dot stays when it has faded out.
    static let faded = 0.3

    /// How long the dot takes to fade out, and to come back, which reads as breathing and
    /// not as blinking.
    static let fadeDuration: CFTimeInterval = 2

    static let animationKey = "fade"

    required init(rootView: SignalSymbol) {
        super.init(rootView: rootView)

        wantsLayer = true

        // A tab's dot is under the title bar, which is nothing to keep clear of.
        safeAreaRegions = []
    }

    /// The dot takes no clicks: they are for the tab or the row it is on.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    /// A layer that leaves its window loses its animations.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        guard window != nil else {
            return
        }

        layer?.add(Self.fade(), forKey: Self.animationKey)
    }

    private static func fade() -> CABasicAnimation {
        let fade = CABasicAnimation(keyPath: #keyPath(CALayer.opacity))

        fade.fromValue = 1
        fade.toValue = faded
        fade.duration = fadeDuration
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fade.autoreverses = true
        fade.repeatCount = .infinity
        fade.isRemovedOnCompletion = false

        return fade
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }
}
