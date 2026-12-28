//
//  CardFlight.swift
//  Zutto
//

import Observation
import SwiftUI

/// How far a swipe has moved a card out of its place, and what follows once the finger lifts. An object, as what is
/// closed then may not hang on SwiftUI's word that an animation is over: a tab stayed open whose card was gone.
@Observable
final class CardFlight {
    /// Below zero to the left. To the right the card stays.
    private(set) var offset: CGFloat = 0

    @ObservationIgnored private let animate: EndingAnimation

    init(animate: EndingAnimation = EndingAnimation()) {
        self.animate = animate
    }

    func move(to distance: CGFloat) {
        offset = min(0, distance)
    }

    func comeBack() {
        withAnimation(.snappy) {
            offset = 0
        }
    }

    /// The card goes on to the left, and its tab is closed.
    func leave(width: CGFloat, close: @escaping () -> Void) {
        animate(.easeOut(duration: 0.2), limit: .milliseconds(400)) {
            offset = -width * 1.5
        } completion: {
            close()

            // The tab went, or its machine refused and it is still there, or there again. The card that
            // was moved out of the way comes back with it, and not before the list has let go of one that
            // went.
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                self.comeBack()
            }
        }
    }
}
