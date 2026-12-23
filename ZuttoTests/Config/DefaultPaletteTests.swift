//
//  DefaultPaletteTests.swift
//  ZuttoTests
//

import AppKit
import Foundation
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The 16 colors a config without a theme has: one set for a light background and one
/// for a dark, each readable on Zutto's default background in its appearance, and what
/// a theme or a `palette` line gives left as it is.
@MainActor
struct DefaultPaletteTests {
    /// The least WCAG contrast every color but the background's own (black on dark,
    /// white on light) has against the default background.
    private static let contrastFloor = 3.0

    /// The least contrast of ANSI blue, which Claude Code's code keywords are drawn in.
    private static let blueFloor = 4.5

    private static let blue = 4

    /// The WCAG relative luminance of a color.
    private static func luminance(_ color: Color) -> Double {
        let linear = [color.red, color.green, color.blue].map { component in
            let value = Double(component) / Double(UInt16.max)

            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }

        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    /// The WCAG contrast ratio of two colors, from 1 to 21.
    private static func contrast(_ one: Color, _ other: Color) -> Double {
        let lighter = max(luminance(one), luminance(other))
        let darker = min(luminance(one), luminance(other))

        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func windowColors(_ config: Config = Config(), in name: NSAppearance.Name) throws -> WindowColors {
        let appearance = try #require(NSAppearance(named: name))

        return config.windowColors(in: appearance)
    }

    // MARK: Readable

    /// The light set on the white background: all 16 are readable, white too, which is
    /// a grey here.
    @Test func lightColorsAreReadableOnTheDefaultLightBackground() throws {
        let colors = try Self.windowColors(in: .aqua)
        let background = colors.background.terminalColor

        #expect(colors.background.isLight)

        for (index, color) in DefaultPalette.light.enumerated() {
            #expect(Self.contrast(color, background) >= Self.contrastFloor, "color \(index)")
        }

        #expect(Self.contrast(DefaultPalette.light[Self.blue], background) >= Self.blueFloor)
    }

    /// The dark set on the system's dark text background: all but black.
    @Test func darkColorsAreReadableOnTheDefaultDarkBackground() throws {
        let colors = try Self.windowColors(in: .darkAqua)
        let background = colors.background.terminalColor

        #expect(!colors.background.isLight)

        for (index, color) in DefaultPalette.dark.enumerated().dropFirst() {
            #expect(Self.contrast(color, background) >= Self.contrastFloor, "color \(index)")
        }

        #expect(Self.contrast(DefaultPalette.dark[Self.blue], background) >= Self.blueFloor)
        #expect(Self.contrast(DefaultPalette.dark[Self.blue + 8], background) >= Self.blueFloor)
    }

    /// Black text on yellow, as `ls -G` shows a world-writable folder, is readable in
    /// the light set.
    @Test func blackOnYellowIsReadableInTheLightSet() {
        #expect(Self.contrast(DefaultPalette.light[0], DefaultPalette.light[3]) >= Self.contrastFloor)
    }

    @Test func eachSetHasSixteenColors() {
        #expect(DefaultPalette.light.count == 16)
        #expect(DefaultPalette.dark.count == 16)
    }

    // MARK: Chosen

    @Test(arguments: [(NSAppearance.Name.aqua, true), (.darkAqua, false)])
    func configWithoutAThemeTakesTheSetOfItsAppearance(name: NSAppearance.Name, isLight: Bool) throws {
        let colors = try Self.windowColors(in: name)

        #expect(colors.palette == DefaultPalette.colors(onLightBackground: isLight).map { WindowColor($0) })
    }

    /// A background the config sets decides, whatever the appearance.
    @Test func backgroundOfTheConfigChoosesTheSet() throws {
        let dark = Config(values: ["background": ["#000000"]])
        let light = Config(values: ["background": ["#fafafa"]])

        #expect(try Self.windowColors(dark, in: .aqua).palette == DefaultPalette.dark.map { WindowColor($0) })
        #expect(try Self.windowColors(light, in: .darkAqua).palette == DefaultPalette.light.map { WindowColor($0) })
    }

    /// A `palette` line wins, and the colors it leaves out are the default ones.
    @Test func paletteLineIsKeptOverTheDefaults() throws {
        let config = Config(values: ["palette": ["4=#123456"]])
        let colors = try Self.windowColors(config, in: .darkAqua)
        var expected = DefaultPalette.dark.map { WindowColor($0) }

        expected[Self.blue] = WindowColor(red8: 0x12, green8: 0x34, blue8: 0x56)

        #expect(colors.palette == expected)
    }

    /// A theme that sets all 16, as the themes that come with Zutto do, keeps them in
    /// either appearance.
    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
    func themeThatSetsEveryColorIsLeftAsItIs(name: NSAppearance.Name) throws {
        let themed = (0..<16).map { String(format: "%d=#%02x%02x%02x", $0, $0 * 16, 0x80, 0xFF - $0 * 16) }
        let config = Config(values: ["background": ["#282c34"], "palette": themed])
        let colors = try Self.windowColors(config, in: name)
        let expected = (0..<16).map { WindowColor(red8: UInt16($0 * 16), green8: 0x80, blue8: UInt16(0xFF - $0 * 16)) }

        #expect(colors.palette == expected)
    }

    // MARK: Told

    /// What the window tells the session side for the tabs no view shows is what a view
    /// in the app's appearance is styled with.
    @Test func sessionSideIsToldTheColorsOfAViewInTheAppsAppearance() throws {
        let view = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        view.config = Config()

        let colors = try #require(view.windowColors)
        let inEffect = Config().windowColorsInEffect

        #expect(colors == inEffect)
        #expect(inEffect.palette == DefaultPalette.colors(onLightBackground: inEffect.background.isLight).map { WindowColor($0) })
    }

    /// The appearance switch gives the view the other set, which it answers `OSC 4`
    /// with.
    @Test func appearanceSwitchChangesTheColorsAndTheirAnswers() async throws {
        let view = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        var sent: [UInt8] = []

        view.appearance = NSAppearance(named: .aqua)
        view.config = Config()
        view.onInput = { sent += $0 }

        #expect(view.windowColors?.palette == DefaultPalette.light.map { WindowColor($0) })

        view.appearance = NSAppearance(named: .darkAqua)
        view.viewDidChangeEffectiveAppearance()

        #expect(view.windowColors?.palette == DefaultPalette.dark.map { WindowColor($0) })

        view.feed(text: "\u{1B}]4;4;?\u{07}")

        await waitUntil { !sent.isEmpty }

        #expect(String(decoding: sent, as: UTF8.self).contains("rgb:5858/a6a6/ffff"))
    }
}
