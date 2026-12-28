//
//  WindowCorner.swift
//  Zutto
//

import UIKit

/// The bottom right corner of the app's window, where an iPhone app has a button of its own. On an iPad the
/// system lays buttons over it, to turn the window and to make it larger, one beside or above the other.
/// It says nowhere where they are, and its own bar does not keep clear of them either, so there the app's
/// buttons begin at the left.
enum WindowCorner {
    static let isTaken = isTaken(on: UIDevice.current.model)

    /// - Parameter model: What the device calls itself. It is an iPad there too, where the app runs as on an
    ///   iPhone and its interface is an iPhone's.
    nonisolated static func isTaken(on model: String) -> Bool {
        model.hasPrefix("iPad")
    }
}
