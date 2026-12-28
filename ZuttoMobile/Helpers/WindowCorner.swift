//
//  WindowCorner.swift
//  Zutto
//

import UIKit

/// The bottom right corner of the app's window, where an iPhone app has a button of its own. On an iPad the
/// system lays buttons over it, to turn the window, which is always there, and to make it as large as the screen,
/// which is not: beside the first while the iPad is upright, and above it while it is turned.
/// It says nowhere where they are, and its own bar does not keep clear of them either, so there the app's
/// buttons begin at the left, and a bar that is as wide as the window goes above them or ends before them.
enum WindowCorner {
    static let isTaken = isTaken(on: UIDevice.current.model)

    /// - Parameter model: What the device calls itself. It is an iPad there too, where the app runs as on an
    ///   iPhone and its interface is an iPhone's.
    nonisolated static func isTaken(on model: String) -> Bool {
        model.hasPrefix("iPad")
    }

    /// What a bar at the bottom leaves free for the system's buttons.
    struct Room: Equatable {
        /// Below it.
        var below: CGFloat = 0

        /// At its right end.
        var beside: CGFloat = 0
    }

    /// One of the buttons with the 20 points it has to the window's edges, and as much as is left between it and the
    /// bar, as they are in iPadOS 27.3.
    private nonisolated static let button: CGFloat = 20 + 48 + 8

    /// The second one, with the 16 points between the two.
    private nonisolated static let second: CGFloat = 48 + 16

    /// Upright a bar goes above both, which leaves it its width. Turned, where the window is half as high and they are one
    /// above the other, it ends before them. Over the keyboard it is clear of them.
    ///
    /// - Parameters:
    ///   - inset: How far the bar's place is from the window's bottom: the height of the keyboard, or the window's own
    ///     margin. A keyboard of keys leaves a low bar of the system's there.
    ///   - isTurned: Whether the iPad lies on its side.
    nonisolated static func room(above inset: CGFloat, isTurned: Bool, isTaken: Bool = isTaken) -> Room {
        guard isTaken else {
            return Room()
        }

        if isTurned {
            return Room(beside: inset < button + second ? button : 0)
        }

        return Room(below: max(0, button - inset))
    }

    /// Whether the iPad lies on its side now. The window has the shape of an iPhone that stands both ways.
    static var isTurned: Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }

        return scenes.first?.effectiveGeometry.interfaceOrientation.isLandscape == true
    }
}
