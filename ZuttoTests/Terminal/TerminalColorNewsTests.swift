//
//  TerminalColorNewsTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// How a program that asked to be told of other colors (`CSI ? 2031 h`) is told: by the
/// view's terminal, with light or dark (`CSI ? 997 ; 1|2 n`), whenever a color changed,
/// and only after the session of a tab behind the relay knows the new colors.
@MainActor
struct TerminalColorNewsTests {
    private static let light = "\u{1B}[?997;2n"
    private static let dark = "\u{1B}[?997;1n"

    private static let darkConfig = Config(values: ["background": ["#102030"], "foreground": ["#a0b0c0"]])
    private static let lightConfig = Config(values: ["background": ["#f0f0f0"], "foreground": ["#202020"]])

    private func view(_ config: Config) -> RelayedTerminalView {
        let view = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        view.config = config

        return view
    }

    /// Whether a call is other than the giving back of what was read.
    private static func isNoGiveBack(_ call: FakeRelaySession.Call) -> Bool {
        if case .giveBack = call {
            return false
        }

        return true
    }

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

    /// Told of any other color, not only of light turning dark: a theme for each
    /// appearance can be dark in both. A config that changes no color tells nothing.
    @Test func programIsToldOfOtherColorsOnly() async throws {
        let terminal = view(Self.darkConfig)
        var sent: [UInt8] = []
        let told = { String(decoding: sent, as: UTF8.self) }

        terminal.onInput = { sent += $0 }
        terminal.feed(text: "\u{1B}[?2031h")
        terminal.config = Config(values: ["background": ["#000000"], "foreground": ["#ffffff"]])
        terminal.config = Self.lightConfig
        terminal.config = Config(values: ["background": ["#f0f0f0"], "foreground": ["#202020"], "font-size": ["15"]])

        await waitUntil { told().count >= 2 * Self.dark.count }

        // Had the last restyle told the program, that would be in by the time a
        // question asked after it is answered.
        terminal.feed(text: "\u{1B}[?996n")

        await waitUntil { told().count >= 3 * Self.dark.count }

        #expect(told() == Self.dark + Self.light + Self.light)
    }

    /// Without a theme the background is the system's: the appearance alone changes it.
    @Test func programIsToldWhenTheAppearanceChangesTheColors() async {
        let terminal = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        var sent: [UInt8] = []

        terminal.appearance = NSAppearance(named: .aqua)
        terminal.config = Config(values: [:])
        terminal.onInput = { sent += $0 }
        terminal.feed(text: "\u{1B}[?2031h")
        terminal.appearance = NSAppearance(named: .darkAqua)
        terminal.viewDidChangeEffectiveAppearance()

        await waitUntil { !sent.isEmpty }

        #expect(String(decoding: sent, as: UTF8.self) == Self.dark)
    }

    /// The theme changed while a fresh view waited for its paint, after it told its
    /// colors: the session hears of the new ones once the view takes over, and then
    /// the program, which the paint says asked to be told.
    @Test func themeThatChangesBeforeThePaintIsToldAfterIt() async throws {
        let shown = view(Self.darkConfig)
        let session = FakeRelaySession()
        let shell = RelayedShell(terminal: shown, session: session)
        let fresh = view(Self.darkConfig)
        let painted = ViewlessTerminal(cols: 60, rows: 12)

        painted.feed("\u{1B}[?2031h")
        shell.attach(fresh)
        fresh.config = Self.lightConfig

        let told = session.calls.count
        let light = try #require(fresh.windowColors)

        session.emit(.painted(painted.paint()))

        await waitUntil { session.calls.contains(.write(Array(Self.light.utf8))) }

        #expect(shell.terminal === fresh)
        #expect(Array(session.calls.dropFirst(told)).filter(Self.isNoGiveBack) == [.restyle(light), .write(Array(Self.light.utf8))])
    }

    @Test func programThatDidNotAskIsNotTold() {
        let terminal = view(Self.darkConfig)
        var sent: [UInt8] = []

        terminal.onInput = { sent += $0 }
        terminal.config = Self.lightConfig

        #expect(terminal.colorScheme == .light)
        #expect(sent.isEmpty)
    }

    /// The view that runs its own shell tells its program too. `cat` on a pty echoes
    /// what it is sent, with `ESC` as `^[`, which then shows on the screen.
    @Test func viewThatRunsItsShellTellsAProgramThatAsked() async {
        let terminal = ZuttoTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let screen = { terminal.terminalContentSnapshot(region: .all)?.rows.map(\.text).joined() ?? "" }

        terminal.config = Self.darkConfig
        terminal.startProcess(executable: "/bin/cat")
        terminal.feed(text: "\u{1B}[?2031h")
        terminal.config = Self.lightConfig

        await waitUntil { screen().contains("[?997;2n") }

        #expect(screen().contains("[?997;2n"))

        terminal.terminate()
    }
}
