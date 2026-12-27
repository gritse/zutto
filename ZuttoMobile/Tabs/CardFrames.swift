//
//  CardFrames.swift
//  Zutto
//

import CoreGraphics
import Observation
import ZuttoEngine

/// Where the cards' pictures are on the screen, for the terminal that shrinks into one and grows out
/// of one. An object, as they move with every step of a scroll and nobody looks then.
@Observable
final class CardFrames {
    static let space = "terminal screen"

    var frames: [WorkspaceTab.ID: CGRect] = [:]
}
