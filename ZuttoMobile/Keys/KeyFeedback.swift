//
//  KeyFeedback.swift
//  Zutto
//

import UIKit

/// What a finger feels as it presses a key of the row. Played by hand and not by
/// `sensoryFeedback`, which plays nothing for a view that goes with the press, as the row
/// does with the key that puts the keyboard away.
@MainActor
enum KeyFeedback {
    private static let generator = UIImpactFeedbackGenerator(style: .light)

    static func play() {
        generator.impactOccurred()
        generator.prepare()
    }
}
