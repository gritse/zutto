//
//  ConfigFileLinesTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// A config file as its lines: put together again it is the same file, and its lines are
/// those the loader reads.
struct ConfigFileLinesTests {
    /// What the made-up files are pieced together from: what ends lines, what looks like
    /// it, the marker, and bytes that are no text.
    private static let pieces: [[UInt8]] = [
        "\n", "\r\n", "\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}", "\u{FEFF}", "\u{301}", "\u{A0}", " ", "é",
        "font-size = 14", "# comment", "=", "\"", ConfigReference.marker,
    ].map { Array($0.utf8) } + [[0xE2], [0xE2, 0x80], [0x80], [0xA8], [0xC2], [0x85], [0xFF], [0x00], [0xEF, 0xBB]]

    private static func file(_ generator: inout SeededGenerator) -> Data {
        Data((0..<Int.random(in: 0...12, using: &generator)).flatMap { _ in pieces.randomElement(using: &generator) ?? [] })
    }

    @Test func anyFileComesBackToTheByte() {
        var generator = SeededGenerator(seed: 1)

        for _ in 0..<1000 {
            let data = Self.file(&generator)

            #expect(ConfigFileLines(data).data == data, "\([UInt8](data))")
        }
    }

    @Test func anyBytesComeBack() {
        var generator = SeededGenerator(seed: 2)

        for _ in 0..<256 {
            let data = Data((0..<200).map { _ in UInt8.random(in: 0...255, using: &generator) })

            #expect(ConfigFileLines(data).data == data)
        }
    }

    /// The loader decodes the whole file and cuts the text; this cuts the bytes. A last
    /// line that is empty is one to the loader and none here.
    @Test func linesAreTheLoaders() {
        var generator = SeededGenerator(seed: 3)

        for _ in 0..<1000 {
            let data = Self.file(&generator)
            let file = ConfigFileLines(data)
            var loaders = ConfigReference.linesAbove(in: ConfigText.decode(data)).map(String.init)

            if file.reference.isEmpty, loaders.last == "" {
                loaders.removeLast()
            }

            #expect(file.lines.map { Array($0.text.utf8) } == loaders.map { Array($0.utf8) }, "\([UInt8](data))")
        }
    }

    @Test(arguments: ["\n", "\r\n", "\r"])
    func newLinesEndAsTheFirstLineThatEndsDoes(end: String) {
        #expect(ConfigFileLines(Data("a = 1\u{2028}b = 2\(end)c = 3\n".utf8)).lineEnd == Array(end.utf8))
    }

    @Test func newLinesEndInANewlineWhereNoLineEnds() {
        #expect(ConfigFileLines(Data("a = 1".utf8)).lineEnd == Array("\n".utf8))
    }

    @Test func whatIsBelowTheMarkerIsNoLine() {
        let file = ConfigFileLines(Data("a = 1\n\(ConfigReference.marker)\nb = 2\n".utf8))

        #expect(file.lines.map(\.text) == ["a = 1"])
        #expect(file.reference == Array("\(ConfigReference.marker)\nb = 2\n".utf8))
    }
}
