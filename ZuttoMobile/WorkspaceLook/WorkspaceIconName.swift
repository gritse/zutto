//
//  WorkspaceIconName.swift
//  Zutto
//

import Foundation

/// What VoiceOver calls the icons a workspace can have. Without a name it reads the symbol's, as
/// "chevron.left.forwardslash.chevron.right".
enum WorkspaceIconName {
    /// `nil` for a symbol the list does not have.
    static func name(of symbol: String) -> LocalizedStringResource? {
        names[symbol]
    }

    private static let names: [String: LocalizedStringResource] = [
        "terminal": "Terminal",
        "apple.terminal": "Terminal Window",
        "chevron.left.forwardslash.chevron.right": "Code",
        "curlybraces": "Braces",
        "swift": "Swift",
        "hammer": "Hammer",
        "wrench.and.screwdriver": "Tools",
        "ladybug": "Ladybug",
        "ant": "Ant",
        "testtube.2": "Test Tubes",
        "cpu": "Chip",
        "server.rack": "Server",
        "externaldrive": "Drive",
        "network": "Network",
        "cloud": "Cloud",
        "shippingbox": "Package",
        "cube": "Cube",
        "gearshape": "Gear",
        "house": "House",
        "building.2": "Buildings",
        "briefcase": "Briefcase",
        "book": "Book",
        "doc.text": "Document",
        "graduationcap": "Graduation Cap",
        "globe": "Globe",
        "cart": "Shopping Cart",
        "star": "Star",
        "heart": "Heart",
        "bolt": "Lightning",
        "flame": "Flame",
        "leaf": "Leaf",
        "sparkles": "Sparkles",
        "flag": "Flag",
        "tag": "Tag",
        "bell": "Bell",
        "lock": "Lock",
        "brain": "Brain",
        "gamecontroller": "Game Controller",
        "paintbrush": "Paintbrush",
        "music.note": "Music Note",
    ]
}
