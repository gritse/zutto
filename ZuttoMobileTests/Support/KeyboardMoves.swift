//
//  KeyboardMoves.swift
//  ZuttoMobileTests
//

import UIKit

/// How often the system's keyboard went away since this was made.
@MainActor
final class KeyboardMoves: NSObject {
    private(set) var away = 0

    override init() {
        super.init()

        NotificationCenter.default.addObserver(self, selector: #selector(wentAway), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    @objc private func wentAway() {
        away += 1
    }
}
