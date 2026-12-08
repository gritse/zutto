//
//  ConfigFontTests.swift
//  HangarTests
//

import AppKit
import Testing
@testable import Hangar

/// The font the terminal is drawn in. The tests run inside the app, so the font that
/// comes with it is there as it is for the person.
@MainActor
struct ConfigFontTests {
    @Test func firstFontFamilyThatIsInstalledIsUsed() {
        let config = Config(values: ["font-family": ["No Such Font", "Menlo", "Monaco"]])

        #expect(config.font.familyName == "Menlo")
    }

    /// The files themselves, so that the test does not pass on a Mac that has the
    /// same family installed.
    @Test func filesOfTheFontThatComesWithTheAppAreAvailableToIt() throws {
        let available = Set((CTFontManagerCopyAvailableFontURLs() as? [URL] ?? []).map(\.standardizedFileURL))

        for style in ["Regular", "Bold", "Italic", "BoldItalic"] {
            let file = try #require(Bundle.main.url(forResource: "JetBrainsMonoNerdFont-\(style)", withExtension: "ttf"))

            #expect(available.contains(file.standardizedFileURL), "\(style)")
        }
    }

    @Test func fontIsTheOneThatComesWithTheAppWithoutAConfig() {
        let font = Config().font

        #expect(font.familyName == Config.bundledFontFamily)
        #expect(font.pointSize == NSFont.systemFontSize)
    }

    @Test func fontThatIsNotInstalledFallsBackToTheOneThatComesWithTheApp() {
        let config = Config(values: ["font-family": ["No Such Font"], "font-size": ["18"]])

        #expect(config.font.familyName == Config.bundledFontFamily)
        #expect(config.font.pointSize == 18)
    }

    @Test func fontTheConfigNamesWinsOverTheOneThatComesWithTheApp() {
        let config = Config(values: ["font-family": ["Menlo"]])

        #expect(config.font.familyName == "Menlo")
    }

    @Test func fontThatComesWithTheAppHasItsBoldAndItalicStyles() {
        let regular = Config().font
        let bold = NSFontManager.shared.convert(regular, toHaveTrait: .boldFontMask)
        let italic = NSFontManager.shared.convert(regular, toHaveTrait: .italicFontMask)

        #expect(bold.fontName == "JetBrainsMonoNF-Bold")
        #expect(italic.fontName == "JetBrainsMonoNF-Italic")
    }
}
