//
//  ScreenFingerprint.swift
//  Zutto
//

import SwiftTerm

/// What a terminal looks like, in a few numbers: enough to tell whether a terminal that
/// read a paint ended up where the headless terminal the paint was built from is. It
/// can be made of either: of a `Terminal`'s copies of its buffers, and of a view's.
///
/// It covers what SwiftTerm lets both be read: the rows of each screen, the cursor, the
/// colors, and the seven modes of `TerminalInputStateSnapshot`. The numbers are the same
/// on every machine and in every run, which `Hasher`'s are not.
public nonisolated struct ScreenFingerprint: Equatable, Sendable {
    /// A part of what a fingerprint covers, which two can differ in. The raw value is
    /// its name in a message, written out so that renaming a case cannot change it.
    public enum Part: String, CaseIterable, Sendable {
        case screen = "screen"
        case alternateScreen = "alternate_screen"
        case cursor = "cursor"
        case modes = "modes"
        case colors = "colors"

        /// What the part is, in words for the log.
        public var name: String {
            switch self {
            case .screen: "the scrollback and the screen"
            case .alternateScreen: "the screen of the full-screen program"
            case .cursor: "the cursor"
            case .modes: "the modes"
            case .colors: "the colors"
            }
        }
    }

    /// The scrollback and the screen, with every cell's text and look.
    var screen: UInt64

    /// The screen a full-screen program draws on, or `nil` while none has the terminal.
    var alternateScreen: UInt64?

    /// Where the cursor is on the screen that is shown.
    var cursor: UInt64

    /// The size of the terminal and the modes that say how typing is sent.
    var modes: UInt64

    /// The default colors and the palette.
    var colors: UInt64

    /// - Parameters:
    ///   - normal: A copy of all of the normal buffer.
    ///   - alternate: A copy of the alternate buffer, while it is the one shown.
    public init(normal: TerminalContentSnapshot, alternate: TerminalContentSnapshot?) {
        self.init(
            normal: normal,
            normalText: normal.withoutColors.ansiRepresentation(),
            alternate: alternate,
            alternateText: alternate?.withoutColors.ansiRepresentation()
        )
    }

    /// - Parameters:
    ///   - normalText: The rows of `normal` as `ansiRepresentation()` writes them
    ///     without colors, for a caller that has made the text already.
    ///   - alternateText: The same of `alternate`.
    package init(
        normal: TerminalContentSnapshot,
        normalText: String,
        alternate: TerminalContentSnapshot?,
        alternateText: String?
    ) {
        let shown = alternate ?? normal
        let palette = normal.palette.map { $0.formatted() }.joined(separator: " ")
        let foreground = normal.foregroundColor?.formatted() ?? "-"
        let background = normal.backgroundColor?.formatted() ?? "-"

        screen = Self.hash(normalText)
        alternateScreen = alternateText.map(Self.hash)
        cursor = Self.hash("\(shown.cursorColumn),\(shown.cursorScreenRow)")
        modes = Self.hash(String(describing: normal.inputState))
        colors = Self.hash("\(foreground) \(background) \(palette)")
    }

    /// The parts this differs from another fingerprint in. None when they are equal.
    public func differences(from other: ScreenFingerprint) -> [Part] {
        Part.allCases.filter { part in
            switch part {
            case .screen: screen != other.screen
            case .alternateScreen: alternateScreen != other.alternateScreen
            case .cursor: cursor != other.cursor
            case .modes: modes != other.modes
            case .colors: colors != other.colors
            }
        }
    }

    /// FNV-1a, 64 bits, over the text's UTF-8 bytes.
    static func hash(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325

        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }

        return hash
    }
}
