//
//  RelayedShellLossTests.swift
//  HangarTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Hangar

/// A tab on the relay whose session goes away without the window's doing: what the
/// tab says in its terminal, and what becomes of its view. The session side is a fake
/// that is told to go.
@MainActor
struct RelayedShellLossTests {
    /// Wide enough that no message wraps.
    private static let frame = CGRect(x: 0, y: 0, width: 2400, height: 600)

    private let terminal = RelayedTerminalView(frame: frame)
    private let session = FakeRelaySession()
    private let shell: RelayedShell

    init() {
        shell = RelayedShell(terminal: terminal, session: session)
        terminal.config = Config()
    }

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// Everything a view shows, line by line.
    private func screen(of view: RelayedTerminalView) -> String {
        (view.terminalContentSnapshot(region: .all)?.rows.map(\.text) ?? []).joined(separator: "\n")
    }

    /// A view as the tab's session makes one: styled, and fed nothing.
    private func freshView() -> RelayedTerminalView {
        let view = RelayedTerminalView(frame: Self.frame)

        view.config = Config()

        return view
    }

    // MARK: What the tab says

    @Test(arguments: [
        SessionLoss.connectionLost,
        .otherVersion,
        .couldNotStart(.spawn(reason: "its program is not in the app")),
    ])
    func sessionThatWentAwayIsSaidInTheViewBelowWhatItShowed(loss: SessionLoss) async {
        session.emit(.appPrinted(bytes("shown before")))
        session.lose(loss)

        await waitUntil { shell.loss != nil }

        let screen = screen(of: terminal)

        #expect(shell.loss == loss)
        #expect(screen.hasPrefix("shown before\n"))
        #expect(screen.contains(loss.message))
        #expect(shell.terminal === terminal)
    }

    /// The loss carries what went wrong as a value, and the words for the person are
    /// made from it here, on the window's side.
    @Test(arguments: [
        (SessionLaunchError.spawn(reason: "its program is not in the app"), "its program is not in the app"),
        (.missingExecutable, "hangar-session is missing from the app."),
        (.pipes(errno: EMFILE), "Too many open files"),
    ])
    func whyASessionCouldNotBeStartedIsPartOfWhatTheTabSays(error: SessionLaunchError, words: String) {
        let message = SessionLoss.couldNotStart(error).message

        #expect(message.hasPrefix("This tab's session could not be started: "))
        #expect(message.contains(words))
    }

    @Test func eachLossHasWordsOfItsOwn() {
        let messages = [
            SessionLoss.connectionLost.message,
            SessionLoss.otherVersion.message,
            SessionLoss.couldNotStart(.missingExecutable).message,
        ]

        #expect(Set(messages).count == 3)
    }

    /// Everything else the app shows goes through the session. This cannot: the
    /// session is what is gone.
    @Test func messageIsNotSentThroughTheSessionThatIsGone() async {
        let told = session.calls

        session.lose(.connectionLost)

        await waitUntil { shell.loss != nil }

        #expect(session.calls == told)
    }

    /// A status would mark the tab for as long as it stays open, and nothing is left
    /// to withdraw it.
    @Test func statusOfAProgramIsWithdrawnWhenItsSessionWentAway() async {
        var reports: [ProgramStatus?] = []

        shell.onProgramStatus = { reports.append($0) }
        session.emit(.programStatusChanged([RelayProgramStatus(id: "", state: .working, app: "test")]))
        session.emit(.alternateScreenChanged(true))

        await waitUntil { shell.isShowingAlternateScreen }

        session.lose(.connectionLost)

        await waitUntil { shell.loss != nil }

        #expect(reports == [ProgramStatus(program: "test", activity: .working), nil])
        #expect(!shell.hasProgramStatus)
        #expect(!shell.isShowingAlternateScreen)
        #expect(!shell.isRunning)
    }

    /// A full-screen program that went with the session took nothing back: its
    /// screen, its colors and the mouse it read. The view is put right first, so the
    /// line is read on the shell's screen, under what was there, and a click is sent
    /// to nobody.
    @Test func whatAFullScreenProgramSetIsTakenBackBeforeTheTabSaysWhatHappened() async {
        session.emit(.appPrinted(bytes("shown before\r\n")))
        session.emit(.appPrinted(bytes("\u{1B}[?1049h\u{1B}[?1002h\u{1B}[?1006h\u{1B}[41;1mthe editor's screen")))
        session.emit(.alternateScreenChanged(true))

        await waitUntil { shell.isShowingAlternateScreen }

        #expect(terminal.terminalInputStateSnapshot()?.isAlternateBuffer == true)
        #expect(terminal.terminalInputStateSnapshot()?.mouseMode != .off)

        session.lose(.connectionLost)

        await waitUntil { shell.loss != nil }

        let screen = screen(of: terminal)

        #expect(terminal.terminalInputStateSnapshot()?.isAlternateBuffer == false)
        #expect(terminal.terminalInputStateSnapshot()?.mouseMode == .off)
        #expect(screen.hasPrefix("shown before\n"))
        #expect(screen.contains(SessionLoss.connectionLost.message))
        #expect(!screen.contains("the editor's screen"))
    }

    /// At a prompt there is no screen to leave. Leaving one all the same would put
    /// the cursor where nothing saved it, and the line over what the tab showed.
    @Test func lineIsWrittenBelowWhatATabAtItsPromptShowed() async {
        session.emit(.appPrinted(bytes("first\r\nsecond\r\nprompt % ")))
        session.lose(.connectionLost)

        await waitUntil { shell.loss != nil }

        let lines = screen(of: terminal)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        #expect(Array(lines.prefix(4)) == ["first", "second", "prompt %", SessionLoss.connectionLost.message])
    }

    @Test func tabWithoutAStatusReportsNoneWhenItsSessionWentAway() async {
        var reports = 0
        var exits = 0

        shell.onProgramStatus = { _ in reports += 1 }
        shell.onExit = { _ in exits += 1 }
        session.lose(.connectionLost)

        await waitUntil { shell.loss != nil }

        #expect(reports == 0)

        // The shell did not end as far as anybody knows: the tab stays as it is.
        #expect(exits == 0)
    }

    // MARK: No loss

    /// The window let go of the session, as it does when the tab closes.
    @Test func sessionTheWindowLetGoOfIsNotLost() async throws {
        session.emit(.appPrinted(bytes("shown before")))
        shell.terminate()

        try await Task.sleep(for: .milliseconds(100))

        #expect(shell.loss == nil)
        #expect(screen(of: terminal).trimmingCharacters(in: .whitespacesAndNewlines) == "shown before")
    }

    @Test func nothingIsSaidOnceTheTabIsGone() async throws {
        var reports = 0

        shell.onProgramStatus = { _ in reports += 1 }
        session.emit(.programStatusChanged([RelayProgramStatus(id: "", state: .working, app: "test")]))

        await waitUntil { shell.hasProgramStatus }

        shell.stopReporting()
        session.lose(.connectionLost)

        try await Task.sleep(for: .milliseconds(100))

        #expect(shell.loss == nil)
        #expect(reports == 1)
        #expect(!screen(of: terminal).contains(SessionLoss.connectionLost.message))
    }

    // MARK: Views

    /// The paint a fresh view waited for never comes. A tab without a view takes the
    /// view as it is, so that there is somewhere to say what happened.
    @Test func viewThatWaitedForItsPaintTakesOverATabWithoutAViewAndSaysWhatHappened() async {
        var attached = 0
        let fresh = freshView()

        shell.onAttach = { attached += 1 }
        session.emit(.detached)

        await waitUntil { shell.terminal == nil }

        shell.attach(fresh)
        session.lose(.connectionLost)

        await waitUntil { shell.terminal === fresh }

        #expect(attached == 1)
        #expect(shell.waiting == nil)
        #expect(screen(of: fresh).contains(SessionLoss.connectionLost.message))
    }

    /// Reattach on a tab whose session went away while it had no view: the fresh view
    /// takes over at once, and no paint is asked of a session that is gone.
    @Test func viewAttachedAfterTheLossTakesOverATabWithoutAViewAtOnce() async {
        var attached = 0
        let fresh = freshView()

        shell.onAttach = { attached += 1 }
        session.emit(.detached)
        session.lose(.connectionLost)

        await waitUntil { shell.loss != nil }

        let told = session.calls

        #expect(shell.terminal == nil)

        shell.attach(fresh)

        #expect(shell.terminal === fresh)
        #expect(attached == 1)
        #expect(session.calls == told)
        #expect(screen(of: fresh).contains(SessionLoss.connectionLost.message))
    }

    /// A tab that has a view keeps it, with what the lost session had shown: a fresh
    /// one could only be empty.
    @Test func tabThatHasAViewKeepsItWhenAFreshOneIsAskedForAfterTheLoss() async {
        var letGo = 0
        var attached = 0

        shell.onLetGo = { _ in letGo += 1 }
        shell.onAttach = { attached += 1 }
        session.emit(.appPrinted(bytes("shown before")))
        session.lose(.connectionLost)

        await waitUntil { shell.loss != nil }

        shell.attach(freshView())

        #expect(shell.terminal === terminal)
        #expect(shell.waiting == nil)
        #expect(letGo == 0)
        #expect(attached == 0)
        #expect(screen(of: terminal).hasPrefix("shown before\n"))
    }

    @Test func viewThatWaitedIsDroppedWhenTheTabStillHasItsOwn() async {
        var attached = 0
        let fresh = freshView()

        shell.onAttach = { attached += 1 }
        shell.attach(fresh)
        session.lose(.connectionLost)

        await waitUntil { shell.loss != nil }

        #expect(shell.terminal === terminal)
        #expect(shell.waiting == nil)
        #expect(attached == 0)
        #expect(screen(of: terminal).contains(SessionLoss.connectionLost.message))
        #expect(!screen(of: fresh).contains(SessionLoss.connectionLost.message))
    }

    // MARK: A session that never started

    /// A tab whose session could not be started says why, in the view it has, and
    /// everything it is asked from then on does nothing.
    @Test func tabOfASessionThatCouldNotBeStartedSaysWhy() async {
        let terminal = RelayedTerminalView(frame: Self.frame)
        let lost = LostSession(.couldNotStart(.spawn(reason: "its program is not in the app")))
        let shell = RelayedShell(terminal: terminal, session: lost)

        terminal.config = Config()
        shell.start(executable: "/bin/zsh", environment: [], name: "-zsh", directory: "/tmp")

        await waitUntil { shell.loss != nil }

        shell.type("typed")
        shell.show("shown")
        shell.clearProgramStatus()
        shell.detach()

        #expect(shell.loss == .couldNotStart(.spawn(reason: "its program is not in the app")))
        #expect(screen(of: terminal).contains("could not be started: its program is not in the app"))
        #expect(!screen(of: terminal).contains("shown"))
        #expect(!shell.isRunning)
        #expect(shell.processes == nil)
        #expect(shell.terminal === terminal)
    }
}
