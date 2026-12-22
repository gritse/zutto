//
//  ConfigFileLines.swift
//  Zutto
//

import Foundation

/// A config file as its lines, each with the bytes it has and the bytes that end it, so
/// that putting them together again gives the same file to the byte, whatever is in it:
/// bytes that are not UTF-8, a byte order mark, line ends of several kinds. Changing a
/// setting changes the lines it is about and no other (`ConfigFileLines+Editing.swift`).
///
/// The lines are the loader's (`ConfigReference.linesAbove`): those above the settings
/// reference. The reference is kept as bytes nobody looks into.
nonisolated struct ConfigFileLines: Equatable, Sendable {
    /// One line: what it says, and what ends it, which is empty for a last line that
    /// nothing ends.
    nonisolated struct Line: Equatable, Sendable {
        var content: [UInt8]
        var end: [UInt8]

        /// The line as the loader reads it.
        var text: String { String(decoding: content, as: UTF8.self) }

        /// What the line sets, or `nil` for a comment, a blank line and any other that
        /// sets nothing.
        var setting: ConfigLine? { ConfigLine(text) }

        var isBlank: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// The lines above the reference, in order.
    var lines: [Line] = []

    /// How a new line ends: as the file's first line that ends as text files do.
    let lineEnd: [UInt8]

    /// From the reference's marker line to the end of the file, or empty without one.
    let reference: [UInt8]

    /// The byte order mark the file begins with, or empty without one.
    private let byteOrderMark: [UInt8]

    /// What ends a line: everything `Character.isNewline` says is one, the pair first,
    /// as it is one end and not two.
    private static let ends = ["\r\n", "\n", "\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}"].map { Array($0.utf8) }

    /// Those a text file is written with.
    private static let usualEnds = ends.prefix(3)

    private static let mark = Array("\u{FEFF}".utf8)

    init(_ data: Data) {
        let bytes = [UInt8](data)

        byteOrderMark = bytes.starts(with: Self.mark) ? Self.mark : []

        var all = Self.lines(of: bytes[byteOrderMark.count...])

        lineEnd = all.first { Self.usualEnds.contains($0.end) }?.end ?? Array("\n".utf8)

        let start = all.firstIndex { ConfigReference.isMarker($0.text) } ?? all.endIndex

        reference = all[start...].flatMap { $0.content + $0.end }
        all.removeSubrange(start...)
        lines = all
    }

    /// The file's bytes. A line that begins with a mark of its own and has come first, as
    /// those before it were taken out, gets the file's before it: the loader takes one
    /// off, and would read the line as another one.
    var data: Data {
        let mark = lines.first?.content.starts(with: Self.mark) == true ? Self.mark : byteOrderMark

        return Data(mark + lines.flatMap { $0.content + $0.end } + reference)
    }

    /// The bytes cut after each end of a line. What is left after the last one is a line
    /// too, unless it is empty.
    private static func lines(of bytes: ArraySlice<UInt8>) -> [Line] {
        var lines: [Line] = []
        var start = bytes.startIndex
        var index = start

        while index < bytes.endIndex {
            guard let end = ends.first(where: { bytes[index...].starts(with: $0) }) else {
                index += 1

                continue
            }

            lines.append(Line(content: Array(bytes[start..<index]), end: end))
            index += end.count
            start = index
        }

        if start < bytes.endIndex {
            lines.append(Line(content: Array(bytes[start...]), end: []))
        }

        return lines
    }
}
