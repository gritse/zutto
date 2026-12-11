//
//  RelayedShellWaitTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The shell on the side with the window, against a real session side whose headless
/// terminal is in the middle of a long command when fresh views attach: the paints wait
/// for the command to end, and the view the tab asked for last still takes over.
///
/// Escape sequences are written with `\u{1B}` for `ESC`.
@MainActor
struct RelayedShellWaitTests {
    private static let config = Config(values: ["background": ["#102030"], "foreground": ["#a0b0c0"]])

    /// How long a test waits for the views: long, as at the start of a full run the main
    /// actor is busy for seconds.
    private static let patience = Duration.seconds(30)

    /// The start of a clipboard command too long to be kept back whole.
    private static let longCommandStart = "\u{1B}]52;c;" + String(repeating: "QUJD", count: 200)

    private let terminal = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    private let inbox = RelayInbox()
    private let session: RelaySession
    private let shell: RelayedShell

    init() {
        session = RelaySession(inbox: inbox)
        shell = RelayedShell(terminal: terminal, session: session)
        terminal.config = Self.config
    }

    private func freshView() -> RelayedTerminalView {
        let view = RelayedTerminalView(frame: .zero)

        view.config = Self.config

        return view
    }

    private func firstLine(of view: RelayedTerminalView) -> String? {
        view.terminalContentSnapshot(region: .all)?.rows.first?.text
    }

    private func shellPrints(_ text: String) {
        inbox.shellPrinted(Array(text.utf8))
        inbox.giveBack(text.utf8.count)
    }

    @Test func twoAttachesWhileTheSessionWaitsEndWithTheLastView() async {
        let first = freshView()
        let second = freshView()

        shellPrints("before " + Self.longCommandStart)
        shell.attach(first)
        shell.attach(second)
        shellPrints("\u{1B}\\after")

        await waitUntil(timeout: Self.patience) { shell.terminal === second && firstLine(of: second) == "before after" }

        #expect(shell.terminal === second)
        #expect(firstLine(of: second) == "before after")

        session.close()
    }

    @Test func attachDetachAndAttachWhileTheSessionWaitsEndWithTheLastView() async {
        let first = freshView()
        let second = freshView()

        shellPrints("before " + Self.longCommandStart)
        shell.attach(first)
        shell.detach()
        shell.attach(second)
        shellPrints("\u{1B}\\after")

        await waitUntil(timeout: Self.patience) { shell.terminal === second && firstLine(of: second) == "before after" }

        #expect(shell.terminal === second)
        #expect(firstLine(of: second) == "before after")

        // A third attach, once nothing waits, is painted as ever.
        let third = freshView()

        shell.attach(third)

        await waitUntil(timeout: Self.patience) { shell.terminal === third }

        #expect(shell.terminal === third)

        session.close()
    }
}
