//
//  RelayScreenColorSchemeTests.swift
//  ZuttoTests
//

import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the screen answers about the window's light or dark and its cursor's color, as
/// the window's terminal answers: `CSI ? 996 n` from the background the window told,
/// and `OSC 12 ; ?` from the cursor's color it told, or else the foreground.
struct RelayScreenColorSchemeTests {
    private static let light = "\u{1B}[?997;2n"
    private static let dark = "\u{1B}[?997;1n"

    /// The sample's colors with a light background, `#f0f0f0`.
    private static var lightColors: WindowColors {
        var colors = WindowColors.sample

        colors.background = WindowColor(red8: 0xF0, green8: 0xF0, blue8: 0xF0)

        return colors
    }

    private func answers(to text: String, on screen: RelayScreen) -> String {
        // Long after anything the window may answer, so that the screen answers itself.
        let (_, answers) = screen.read(Array(text.utf8)[...], at: .now + .seconds(10))

        return String(decoding: answers, as: UTF8.self)
    }

    // MARK: Light or dark

    @Test(arguments: [
        (WindowColor(red8: 0xFF, green8: 0xFF, blue8: 0xFF), true),
        (WindowColor(red8: 0xF0, green8: 0xF0, blue8: 0xF0), true),
        (WindowColor(red8: 0x80, green8: 0x80, blue8: 0x80), true),
        (WindowColor(red8: 0x7F, green8: 0x7F, blue8: 0x7F), false),
        (WindowColor(red8: 0x10, green8: 0x20, blue8: 0x30), false),
        (WindowColor(red8: 0, green8: 0, blue8: 0), false),
        // Green weighs most and blue least, as in Neovim's judgement.
        (WindowColor(red8: 0, green8: 0xFF, blue8: 0), true),
        (WindowColor(red8: 0xFF, green8: 0, blue8: 0xFF), false),
    ])
    func colorIsLightByItsLuma(color: WindowColor, isLight: Bool) {
        #expect(color.isLight == isLight)
    }

    @Test func schemeIsTheBackgroundsLightOrDark() {
        let screen = RelayScreen()

        screen.restyle(.sample)

        #expect(answers(to: "\u{1B}[?996n", on: screen) == Self.dark)

        screen.restyle(Self.lightColors)

        #expect(answers(to: "\u{1B}[?996n", on: screen) == Self.light)

        screen.restyle(.sample)

        #expect(answers(to: "\u{1B}[?996n", on: screen) == Self.dark)
    }

    /// The window's terminal tells a program that asked to be told: the screen's news
    /// would be a second one.
    @Test func screenWithAWindowDoesNotTellOfAChange() {
        let screen = RelayScreen()

        screen.restyle(.sample)
        _ = answers(to: "\u{1B}[?2031h", on: screen)

        #expect(screen.restyle(Self.lightColors).isEmpty)
        #expect(answers(to: "\u{1B}[?996n", on: screen) == Self.light)
    }

    /// A window that connects to a session that ran without it restyles it before it
    /// attaches. When the theme turned meanwhile, the screen tells the program, as
    /// nobody else does.
    @Test func screenWithoutAWindowTellsOfAChange() {
        let screen = RelayScreen()

        screen.restyle(.sample)
        _ = answers(to: "\u{1B}[?2031h", on: screen)
        _ = screen.detach()

        #expect(String(decoding: screen.restyle(Self.lightColors, ifChanged: true), as: UTF8.self) == Self.light)
        #expect(screen.restyle(Self.lightColors).isEmpty)
        #expect(String(decoding: screen.restyle(.sample), as: UTF8.self) == Self.dark)
    }

    /// Two dark themes, as `light:X,dark:Y` may have: the scheme stays, but a program
    /// that asks for the colors again when it is told has to be told.
    @Test func screenWithoutAWindowTellsOfOtherColorsOfTheSameScheme() {
        let screen = RelayScreen()
        var otherDark = WindowColors.sample

        otherDark.background = WindowColor(red8: 0x30, green8: 0x10, blue8: 0x10)

        screen.restyle(.sample)
        _ = answers(to: "\u{1B}[?2031h", on: screen)
        _ = screen.detach()

        #expect(String(decoding: screen.restyle(otherDark), as: UTF8.self) == Self.dark)
        #expect(answers(to: "\u{1B}]11;?\u{07}", on: screen) == "\u{1B}]11;rgb:3030/1010/1010\u{1B}\\")
    }

    @Test func screenWithoutAWindowSaysNothingToAProgramThatDidNotAsk() {
        let screen = RelayScreen()

        screen.restyle(.sample)
        _ = screen.detach()

        #expect(screen.restyle(Self.lightColors).isEmpty)
        #expect(answers(to: "\u{1B}[?996n", on: screen) == Self.light)
    }

    // MARK: The cursor's color

    /// A window whose config has no cursor color draws it in the foreground color.
    @Test func cursorColorIsTheForegroundWithoutOneOfTheWindows() {
        let screen = RelayScreen()

        screen.restyle(.sample)

        #expect(answers(to: "\u{1B}]12;?\u{07}", on: screen) == "\u{1B}]12;rgb:a0a0/b0b0/c0c0\u{1B}\\")
    }

    @Test func cursorColorIsTheWindowsUntilAProgramSetsOne() {
        let screen = RelayScreen()
        var colors = WindowColors.sample

        colors.cursor = WindowColor(red8: 0xFF, green8: 0, blue8: 0)
        screen.restyle(colors)

        #expect(answers(to: "\u{1B}]12;?\u{07}", on: screen) == "\u{1B}]12;rgb:ffff/0000/0000\u{1B}\\")

        _ = answers(to: "\u{1B}]12;#00ff00\u{07}", on: screen)

        #expect(answers(to: "\u{1B}]12;?\u{07}", on: screen) == "\u{1B}]12;rgb:0000/ffff/0000\u{1B}\\")

        // The window's terminal keeps the program's when it is styled again.
        screen.restyle(colors)

        #expect(answers(to: "\u{1B}]12;?\u{07}", on: screen) == "\u{1B}]12;rgb:0000/ffff/0000\u{1B}\\")

        _ = answers(to: "\u{1B}]112\u{07}", on: screen)

        #expect(answers(to: "\u{1B}]12;?\u{07}", on: screen) == "\u{1B}]12;rgb:ffff/0000/0000\u{1B}\\")

        colors.cursor = nil
        screen.restyle(colors)

        #expect(answers(to: "\u{1B}]12;?\u{07}", on: screen) == "\u{1B}]12;rgb:a0a0/b0b0/c0c0\u{1B}\\")
    }
}
