//
//  WindowAppearanceTests.swift
//  ZuttoTests
//

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The window's appearance goes by the background of the terminal, and the theme by the
/// Mac's appearance: neither is chosen by the other.
@MainActor
final class WindowAppearanceTests {
    private let folder: TemporaryFolder
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: .titled, backing: .buffered, defer: true)

    init() throws {
        folder = try TemporaryFolder()
        window.isReleasedWhenClosed = false

        try write("background = #eff1f5\nforeground = #4c4f69\n", to: "themes/Day")
        try write("background = #2e3440\nforeground = #d8dee9\n", to: "themes/Night")
        try write("foreground = #808080\n", to: "themes/Bare")
    }

    private func write(_ text: String, to name: String) throws {
        let file = folder.url.appending(path: name)

        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func load(_ config: String, isDark: Bool) throws -> Config {
        try write(config, to: "config")

        return FileConfigLoader(directory: folder.url).load(isDark: isDark)
    }

    /// Runs the body on a Mac that looks so, as far as the app is concerned.
    private func onAMac(isDark: Bool, _ body: () throws -> Void) rethrows {
        let usual = NSApplication.shared.appearance

        NSApplication.shared.appearance = .named(isDark: isDark)
        defer { NSApplication.shared.appearance = usual }

        try body()
    }

    // MARK: The decision

    @Test(arguments: [
        ("theme = Day", false, false), ("theme = Day", true, false), ("theme = Night", false, true), ("theme = Night", true, true),
        ("theme = light:Day,dark:Night", false, false), ("theme = light:Day,dark:Night", true, true),
        // The other way round, it is still the background that counts.
        ("theme = light:Night,dark:Day", false, true), ("theme = light:Night,dark:Day", true, false),
        ("background = #ffffff", true, false), ("background = 000", false, true), ("theme = Night\nbackground = #fafafa", true, false),
        ("theme = Day\nmacos-titlebar-style = native", true, false),
    ])
    func windowGoesWithTheBackground(config: String, isMacDark: Bool, isWindowDark: Bool) throws {
        let config = try load(config, isDark: isMacDark)

        #expect(config.isBackgroundDark == isWindowDark)
        #expect(config.colorScheme(isMacDark: isMacDark) == (isWindowDark ? .dark : .light))
    }

    @Test(arguments: ["", "theme = Bare", "theme = Nowhere", "background = sky", "foreground = #ffffff"], [false, true])
    func windowIsAsTheMacIsWithoutABackground(config: String, isMacDark: Bool) throws {
        let config = try load(config, isDark: isMacDark)

        #expect(config.isBackgroundDark == nil)
        #expect(config.colorScheme(isMacDark: isMacDark) == (isMacDark ? .dark : .light))
    }

    // MARK: The Mac's appearance

    @Test func theMacsAppearanceIsTheAppsAndNotTheWindows() {
        let system = SystemAppearance()
        let isDark = system.isDark

        window.appearance = .named(isDark: !isDark)

        #expect(window.effectiveAppearance.isDark == !isDark)
        #expect(system.isDark == isDark)

        onAMac(isDark: !isDark) {
            #expect(system.isDark == !isDark)
        }

        #expect(system.isDark == isDark)
    }

    /// With a pair the wrong way round, a theme chosen by the window's appearance would
    /// change the window, which would change the theme.
    @Test(arguments: [false, true])
    func themeAndWindowDoNotChangeEachOther(isMacDark: Bool) throws {
        try onAMac(isDark: isMacDark) {
            let system = SystemAppearance()
            var state = WorkspacesState()

            for _ in 1...3 {
                let effects = workspacesReduce(state: &state, action: .config(.appearanceChanged(isDark: system.isDark)))

                #expect(effects == [.config(.load(isDark: isMacDark))])

                _ = workspacesReduce(state: &state, action: .config(.loaded(try load("theme = light:Night,dark:Day", isDark: state.isDark))))
                window.appearance = .named(isDark: state.config.colorScheme(isMacDark: system.isDark) == .dark)

                #expect(window.effectiveAppearance.isDark == !isMacDark)
                #expect(system.isDark == isMacDark)
            }
        }
    }

    // MARK: Colours

    /// Text without a colour of its own is the system's: black on a light background and
    /// white on a dark one. The agent is told the same as a view shows, in no window yet or
    /// in one that still has the appearance from before.
    @Test(arguments: [false, true], ["#eff1f5", "#2e3440"])
    func textIsReadOnTheBackgroundWhateverTheMacIs(isMacDark: Bool, background: String) throws {
        try onAMac(isDark: isMacDark) {
            let config = Config(values: ["background": [background]])
            let view = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))

            view.config = config

            let colors = config.windowColorsInEffect

            #expect(colors.foreground.isLight != colors.background.isLight)
            #expect(view.windowColors == colors)

            window.appearance = .named(isDark: colors.background.isLight)
            window.contentView?.addSubview(view)
            view.viewDidChangeEffectiveAppearance()

            #expect(view.windowColors == colors)
        }
    }

    /// The line is made while the window still has the appearance from before.
    @Test func lineBetweenPanesIsOfTheAppearanceItIsDrawnIn() throws {
        for isDark in [false, true] {
            var line: NSColor?
            var colors: [NSColor] = []

            NSAppearance.named(isDark: !isDark)?.performAsCurrentDrawingAppearance {
                line = Config().splitDividerColor
            }

            NSAppearance.named(isDark: isDark)?.performAsCurrentDrawingAppearance {
                colors = [line, NSColor.textBackgroundColor].compactMap { $0?.usingColorSpace(.sRGB) }
            }

            try #require(colors.count == 2)
            #expect(abs(colors[0].brightnessComponent - colors[1].brightnessComponent) < 0.15)
            #expect(colors[0].brightnessComponent < colors[1].brightnessComponent)
        }
    }

    /// Without a background the colours go on following the Mac.
    @Test func systemsColoursFollowTheMac() {
        for isDark in [false, true] {
            onAMac(isDark: isDark) {
                #expect(Config().windowColorsInEffect.background.isLight == !isDark)
                #expect(Config().windowColorsInEffect.foreground.isLight == isDark)
            }
        }
    }
}
