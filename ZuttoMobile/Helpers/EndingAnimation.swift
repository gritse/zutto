//
//  EndingAnimation.swift
//  Zutto
//

import SwiftUI

/// SwiftUI's `withAnimation`, with an end that always comes. SwiftUI's own stayed away once, with the animation long
/// at rest (iOS 27.3, a phone on its side with the keyboard up): whoever waited for it waited for good.
struct EndingAnimation {
    /// SwiftUI's own; a test has one that says no end.
    var run: (_ animation: Animation, _ change: () -> Void, _ completion: @escaping () -> Void) -> Void = { animation, change, completion in
        withAnimation(animation, change, completion: completion)
    }

    /// - Parameters:
    ///   - limit: How long the end is waited for at most, longer than the animation takes.
    ///   - completion: Called once, for this change alone.
    func callAsFunction(_ animation: Animation, limit: Duration, change: () -> Void, completion: @escaping () -> Void) {
        let end = End(completion)

        run(animation, change) { end.came() }

        Task {
            try? await Task.sleep(for: limit)
            end.came()
        }
    }

    private final class End {
        private var completion: (() -> Void)?

        init(_ completion: @escaping () -> Void) {
            self.completion = completion
        }

        func came() {
            let completion = completion

            self.completion = nil
            completion?()
        }
    }
}
