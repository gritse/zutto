//
//  TerminalColorSchemeTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a tab's terminal answers about its light or dark, `CSI ? 996 n`, in both views
/// and in the headless terminal of a tab behind the relay.
@MainActor
final class TerminalColorSchemeTests {
    private static let light = "\u{1B}[?997;2n"
    private static let dark = "\u{1B}[?997;1n"

    private static let darkConfig = Config(values: ["background": ["#102030"], "foreground": ["#a0b0c0"]])
    private static let lightConfig = Config(values: ["background": ["#f0f0f0"], "foreground": ["#202020"]])

    private let folder: TemporaryFolder

    init() throws {
        folder = try TemporaryFolder()

        try FileManager.default.createDirectory(at: folder.url.appending(path: "themes"), withIntermediateDirectories: true)
        try "background = #f0f0f0\nforeground = #202020\n".write(to: folder.url.appending(path: "themes/Day"), atomically: true, encoding: .utf8)
        try "background = #101010\nforeground = #e0e0e0\n".write(to: folder.url.appending(path: "themes/Night"), atomically: true, encoding: .utf8)
    }

    private func view(_ config: Config) -> RelayedTerminalView {
        let view = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        view.config = config

        return view
    }

    /// The config as the app reads it, with `theme` set to this, for an appearance.
    private func config(theme: String, isDark: Bool) throws -> Config {
        try "theme = \(theme)\n".write(to: folder.url.appending(path: "config"), atomically: true, encoding: .utf8)

        return FileConfigLoader(directory: folder.url).load(isDark: isDark)
    }

    /// What the view and the headless terminal styled with the view's colors answer.
    private func answers(to question: String, in view: RelayedTerminalView) async throws -> (view: String, headless: String) {
        var viewAnswered: [UInt8] = []

        view.onInput = { viewAnswered += $0 }

        let screen = RelayScreen()

        screen.restyle(try #require(view.windowColors))

        let (_, headless) = screen.read(Array(question.utf8)[...])

        view.feed(byteArray: Array(question.utf8)[...])

        await waitUntil { !viewAnswered.isEmpty }

        return (String(decoding: viewAnswered, as: UTF8.self), String(decoding: headless, as: UTF8.self))
    }

    @Test func darkBackgroundAnswersDark() async throws {
        let (view, headless) = try await answers(to: "\u{1B}[?996n", in: view(Self.darkConfig))

        #expect(view == Self.dark)
        #expect(headless == Self.dark)
    }

    @Test func lightBackgroundAnswersLight() async throws {
        let (view, headless) = try await answers(to: "\u{1B}[?996n", in: view(Self.lightConfig))

        #expect(view == Self.light)
        #expect(headless == Self.light)
    }

    /// The theme's half for the appearance decides it, through its background.
    @Test(arguments: [(false, "\u{1B}[?997;2n"), (true, "\u{1B}[?997;1n")])
    func themeForEachAppearanceAnswersAsItsHalfIs(isDark: Bool, expected: String) async throws {
        let config = try config(theme: "light:Day,dark:Night", isDark: isDark)
        let (view, headless) = try await answers(to: "\u{1B}[?996n", in: view(config))

        #expect(view == expected)
        #expect(headless == expected)
    }

    /// A fixed light theme is light in the dark appearance too, and a fixed dark one
    /// dark in the light appearance.
    @Test(arguments: [("Day", true, "\u{1B}[?997;2n"), ("Night", false, "\u{1B}[?997;1n")])
    func fixedThemeAnswersAsItIsWhateverTheAppearance(theme: String, isDark: Bool, expected: String) async throws {
        let config = try config(theme: theme, isDark: isDark)
        let terminal = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        terminal.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        terminal.config = config

        let (view, headless) = try await answers(to: "\u{1B}[?996n", in: terminal)

        #expect(view == expected)
        #expect(headless == expected)
    }

    /// Without a theme the background is the system's, which follows the appearance.
    @Test(arguments: [(NSAppearance.Name.aqua, "\u{1B}[?997;2n"), (.darkAqua, "\u{1B}[?997;1n")])
    func configWithoutColorsAnswersAsTheAppearanceIs(appearance: NSAppearance.Name, expected: String) async throws {
        let terminal = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        terminal.appearance = NSAppearance(named: appearance)
        terminal.config = Config(values: [:])

        let (view, headless) = try await answers(to: "\u{1B}[?996n", in: terminal)

        #expect(view == expected)
        #expect(headless == expected)
    }

    /// The view that runs its own shell records it too.
    @Test func viewThatRunsItsShellIsLightOrDarkAsItsBackground() {
        let terminal = ZuttoTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        terminal.config = Self.lightConfig

        #expect(terminal.colorScheme == .light)

        terminal.config = Self.darkConfig

        #expect(terminal.colorScheme == .dark)
    }
}
