//
//  DefaultPaletteScreenTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The default colors on the session side: what the headless terminal of a tab no
/// window shows answers and tells once the window restyled it with them.
@MainActor
struct DefaultPaletteScreenTests {
    private static let light = "\u{1B}[?997;2n"
    private static let dark = "\u{1B}[?997;1n"

    private static let blue = 4

    private func answers(to text: String, on screen: RelayScreen) -> String {
        // Long after anything the window may answer, so that the screen answers itself.
        let (_, answers) = screen.read(Array(text.utf8)[...], at: .now + .seconds(10))

        return String(decoding: answers, as: UTF8.self)
    }

    /// What the screen answers `OSC 4 ; index ; ?` with: the color as SwiftTerm writes it.
    private func paletteAnswer(_ index: Int, on screen: RelayScreen) -> String {
        answers(to: "\u{1B}]4;\(index);?\u{07}", on: screen)
    }

    private static func colors(_ config: Config = Config(), in name: NSAppearance.Name) throws -> WindowColors {
        let appearance = try #require(NSAppearance(named: name))

        return config.windowColors(in: appearance)
    }

    /// The window's colors but for the other appearance's set alone, as a theme for the
    /// background would leave the palette to the defaults.
    @Test func otherSetAloneIsToldAnsweredAndResetTo() throws {
        let screen = RelayScreen()
        let colors = try Self.colors(in: .aqua)
        var other = colors

        other.palette = DefaultPalette.dark.map { WindowColor($0) }
        screen.restyle(colors)
        _ = answers(to: "\u{1B}[?2031h", on: screen)
        _ = screen.detach()

        #expect(String(decoding: screen.restyle(other, ifChanged: true), as: UTF8.self) == Self.light)

        let darkBlue = DefaultPalette.dark[Self.blue].formatted()

        #expect(paletteAnswer(Self.blue, on: screen).contains(darkBlue))

        _ = answers(to: "\u{1B}]4;\(Self.blue);#010203\u{07}", on: screen)

        #expect(!paletteAnswer(Self.blue, on: screen).contains(darkBlue))

        _ = answers(to: "\u{1B}]104;\(Self.blue)\u{07}", on: screen)

        #expect(paletteAnswer(Self.blue, on: screen).contains(darkBlue))
    }

    /// Which set a background gets and what `CSI ? 996 n` answers for it agree, at the
    /// line between the two.
    @Test(arguments: [("#808080", true), ("#7f7f7f", false)])
    func setAndSchemeAgreeAtTheLine(background: String, isLight: Bool) throws {
        let screen = RelayScreen()
        let colors = try Self.colors(Config(values: ["background": [background]]), in: .darkAqua)

        screen.restyle(colors)

        #expect(colors.palette == DefaultPalette.colors(onLightBackground: isLight).map { WindowColor($0) })
        #expect(answers(to: "\u{1B}[?996n", on: screen) == (isLight ? Self.light : Self.dark))
    }

    /// The 240 colors after the 16 follow from them: the blue corner of the cube is
    /// the set's blue.
    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
    func derivedBlueIsTheSetsBlue(name: NSAppearance.Name) throws {
        let screen = RelayScreen()
        let colors = try Self.colors(in: name)

        screen.restyle(colors)

        let answer = paletteAnswer(21, on: screen)
        let parts = try #require(answer.split(separator: "rgb:").last?.prefix(14).split(separator: "/"))
        let derived = parts.compactMap { UInt16($0, radix: 16) }
        let blue = colors.palette[Self.blue]

        #expect(derived.count == 3)

        // The derivation goes through Lab and back: within one step of 8 bits.
        for (derived, expected) in zip(derived, [blue.red, blue.green, blue.blue]) {
            #expect(abs(Int(derived) - Int(expected)) <= 0x101, "\(answer)")
        }
    }
}
