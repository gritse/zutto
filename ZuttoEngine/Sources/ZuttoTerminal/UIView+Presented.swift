//
//  UIView+Presented.swift
//  ZuttoTerminal
//

#if os(iOS)

public import UIKit

extension UIView {
    /// Whether a sheet, a cover or an alert is presented over the screen the view is in: the topmost screen that is
    /// presented in its window is not the view's own. A view whose own screen is presented, as a terminal's page in a
    /// sheet, is under nothing. Whoever takes the keyboard under one brings it up over it.
    public var isUnderAPresentedScreen: Bool {
        guard var top = window?.rootViewController, top.presentedViewController != nil else {
            return false
        }

        while let presented = top.presentedViewController {
            top = presented
        }

        return !isDescendant(of: top.view)
    }

    /// Whether a key that reaches the view was meant for what is presented over its screen. A sheet puts the keyboard
    /// away, and a question before closing does not: the view behind it still gets every key of a hardware keyboard. On
    /// its way out it counts for nothing, so that whoever types on loses no letter.
    public var isBehindAPresentedScreen: Bool {
        guard let first = window?.rootViewController?.presentedViewController, !first.isBeingDismissed else {
            return false
        }

        return isUnderAPresentedScreen
    }
}

#endif
