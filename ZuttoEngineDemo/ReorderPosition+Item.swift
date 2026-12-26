//
//  ReorderPosition+Item.swift
//  ZuttoEngineDemo
//

import SwiftUI

extension ReorderDifference.Destination.Position {
    /// The item to stand before, as the engine's `move` takes it: `nil` for the end.
    var item: ItemID? {
        switch self {
        case .before(let item): item
        case .end: nil
        }
    }
}
