//
//  DemoRow.swift
//  ZuttoEngine
//

/// A line of a demo's terminal, in pieces that each have their colours, as the numbers of an SGR
/// sequence. One that is longer than the grid goes on in the next row, as the terminal does it.
nonisolated struct DemoRow: ExpressibleByStringInterpolation, Sendable {
    private struct Piece {
        let text: String
        let style: String
    }

    private var pieces: [Piece]

    init(_ text: String, _ style: String = "") {
        pieces = [Piece(text: text, style: style)]
    }

    init(stringLiteral value: String) {
        self.init(value)
    }

    static func + (one: DemoRow, other: DemoRow) -> DemoRow {
        var row = one

        row.pieces += other.pieces

        return row
    }

    /// What it says, without its colours.
    var text: String {
        pieces.map(\.text).joined()
    }

    private var coloured: String {
        pieces.map { $0.style.isEmpty ? $0.text : "\u{1B}[\($0.style)m\($0.text)\u{1B}[0m" }.joined()
    }

    /// The rows on an empty screen with nothing above it, the cursor behind the last one. What does not fit goes above
    /// the screen, where it can be scrolled to.
    ///
    /// It asks for a paste to be marked as one (`DemoLine`). The cursor stands still: a UI test waits for every animation to end, and one that blinks never does.
    static func screen(_ rows: [DemoRow]) -> [UInt8] {
        Array(("\u{1B}[0m\u{1B}[H\u{1B}[2J\u{1B}[3J\u{1B}[2 q\u{1B}[?2004h" + rows.map(\.coloured).joined(separator: "\r\n")).utf8)
    }
}
