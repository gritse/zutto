//
//  ConfigThemesTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// The themes a config can name: the person's own first, then the bundled ones.
@MainActor
final class ConfigThemesTests {
    private let folder: TemporaryFolder

    init() throws {
        folder = try TemporaryFolder()
    }

    private func write(_ name: String, in subfolder: String) throws {
        let url = folder.url.appending(path: subfolder)

        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try "background = #000000\n".write(to: url.appending(path: name), atomically: true, encoding: .utf8)
    }

    @Test func ownThemesComeFirstAndEachNameOnce() throws {
        try write("Mine", in: "own")
        try write("Dracula", in: "own")
        try write("Dracula", in: "bundled")
        try write("Alpha", in: "bundled")

        let themes = ConfigThemes(own: folder.url.appending(path: "own"), bundled: folder.url.appending(path: "bundled"))

        #expect(themes.names == ["Dracula", "Mine", "Alpha"])
        #expect(themes.contains("Alpha"))
        #expect(themes.contains("Mine"))
        #expect(!themes.contains("Nope"))
    }

    @Test func noFoldersNoThemes() {
        let themes = ConfigThemes(own: folder.url.appending(path: "none"), bundled: nil)

        #expect(themes.names.isEmpty)
        #expect(!themes.contains("Dracula"))
    }
}
