//
//  WindowColor.swift
//  Zutto
//

import SwiftTerm

/// One color of a window's terminal, as the window tells it to the session side: red,
/// green and blue in 16 bits each, which is what a terminal answers a program with
/// (`rgb:a0a0/b0b0/c0c0`).
///
/// A value of the session side's own, and not SwiftTerm's `Color`, which is a class
/// without a way to be written into a message.
public nonisolated struct WindowColor: Equatable, Sendable, Codable {
    var red: UInt16
    var green: UInt16
    var blue: UInt16

    /// The names in a message, which a renamed property must not change.
    private enum CodingKeys: String, CodingKey {
        case red, green, blue
    }

    init(red: UInt16, green: UInt16, blue: UInt16) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// The color as the window's terminal has it.
    public init(_ color: Color) {
        red = color.red
        green = color.green
        blue = color.blue
    }

    /// The color as a terminal takes it.
    package var terminalColor: Color {
        Color(red: red, green: green, blue: blue)
    }

    /// Whether the color is a light one, as a background: a terminal with it answers
    /// light to `CSI ? 996 n`. Light is a luma, 0.299 R + 0.587 G + 0.114 B, of half
    /// or more: what Neovim judges the background by when it asks `OSC 11 ; ?`, so the
    /// two ways a program can find out agree.
    public var isLight: Bool {
        let luma = 0.299 * Double(red) + 0.587 * Double(green) + 0.114 * Double(blue)

        return luma >= 0.5 * Double(UInt16.max)
    }
}
