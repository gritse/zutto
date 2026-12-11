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

/// What a tab's terminal answers about its light or dark and its cursor's color, in
/// both views and in the headless terminal of a tab behind the relay, and how a program
/// that asked to be told is told of a change.
@MainActor
final class TerminalColorSchemeTests {
    private static let light = "\u{1B}[?997;2n"
    private static let dark = "\u{1B}[?997;1n"

    private static let darkConfig = Config(values: ["background": ["#102030"], "foreground": ["#a0b0c0"]])
    private static let lightConfig = Config(values: ["background": ["#f0f0f0"], "foreground": ["#202020"]])

    private static let cursorConfig = Config(values: [
        "background": ["#102030"],
        "foreground": ["#00ff00"],
        "cursor-color": ["#ff0000"],
    ])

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

    // MARK: Light or dark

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

    // MARK: Telling a program of a change

    /// The session is told the new colors before the program is told of the change, so
    /// that what the program asks next is answered with them.
    @Test func programThatAskedIsToldOfAChangeAfterTheSession() async throws {
        let terminal = view(Self.darkConfig)
        let session = FakeRelaySession()
        let shell = RelayedShell(terminal: terminal, session: session)

        terminal.feed(text: "\u{1B}[?2031h")
        terminal.config = Self.lightConfig

        let lightColors = try #require(terminal.windowColors)

        await waitUntil { session.calls.contains(.write(Array(Self.light.utf8))) }

        let restyled = try #require(session.calls.firstIndex(of: .restyle(lightColors)))
        let told = try #require(session.calls.firstIndex(of: .write(Array(Self.light.utf8))))

        #expect(restyled < told)
        withExtendedLifetime(shell) {}
    }

    @Test func programIsToldOnlyOfARealChange() async throws {
        let terminal = view(Self.darkConfig)
        var sent: [UInt8] = []

        terminal.onInput = { sent += $0 }
        terminal.feed(text: "\u{1B}[?2031h")
        terminal.config = Config(values: ["background": ["#000000"], "foreground": ["#ffffff"]])
        terminal.config = Self.lightConfig
        terminal.config = Config(values: ["background": ["#ffffff"], "foreground": ["#000000"]])

        await waitUntil { !sent.isEmpty }

        // The last restyle changed nothing: had it told the program, that would be in
        // by the time a question asked after it is answered.
        terminal.feed(text: "\u{1B}[?996n")

        await waitUntil { String(decoding: sent, as: UTF8.self).count > Self.light.count }

        #expect(String(decoding: sent, as: UTF8.self) == Self.light + Self.light)
    }

    @Test func programThatDidNotAskIsNotTold() {
        let terminal = view(Self.darkConfig)
        var sent: [UInt8] = []

        terminal.onInput = { sent += $0 }
        terminal.config = Self.lightConfig

        #expect(terminal.colorScheme == .light)
        #expect(sent.isEmpty)
    }

    /// The view that runs its own shell records it too.
    @Test func viewThatRunsItsShellIsLightOrDarkAsItsBackground() {
        let terminal = ZuttoTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        terminal.config = Self.lightConfig

        #expect(terminal.colorScheme == .light)

        terminal.config = Self.darkConfig

        #expect(terminal.colorScheme == .dark)
    }

    // MARK: The cursor's color

    @Test func cursorColorOfTheConfigIsTheAnswer() async throws {
        let terminal = view(Self.cursorConfig)

        #expect(terminal.windowColors?.cursor == WindowColor(red8: 0xFF, green8: 0, blue8: 0))

        let (view, headless) = try await answers(to: "\u{1B}]12;?\u{07}", in: terminal)

        #expect(view == "\u{1B}]12;rgb:ffff/0000/0000\u{1B}\\")
        #expect(headless == view)
    }

    /// Without one the cursor is drawn in the foreground color, which is the answer.
    @Test func withoutACursorColorTheForegroundIsTheAnswer() async throws {
        let terminal = view(Self.darkConfig)

        #expect(terminal.windowColors?.cursor == nil)

        let (view, headless) = try await answers(to: "\u{1B}]12;?\u{07}", in: terminal)

        #expect(view == "\u{1B}]12;rgb:a0a0/b0b0/c0c0\u{1B}\\")
        #expect(headless == view)
    }

    /// A program's cursor color takes the config's place until the program gives it back.
    @Test func cursorColorAProgramGaveBackIsTheConfigsAgain() async throws {
        let terminal = view(Self.cursorConfig)

        terminal.feed(text: "\u{1B}]12;#0000ff\u{07}\u{1B}]112\u{07}")

        let (view, _) = try await answers(to: "\u{1B}]12;?\u{07}", in: terminal)

        #expect(view == "\u{1B}]12;rgb:ffff/0000/0000\u{1B}\\")
    }
}
