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

    /// The lines a view shows down to the last one that has something on it, each
    /// without the blanks at its end.
    private func lines(of view: RelayedTerminalView) -> [String] {
        let lines = screen(of: view)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        return Array(lines[...(lines.lastIndex { !$0.isEmpty } ?? -1)])
    }

    /// A view as the tab's session makes one: styled, and fed nothing.
    private func freshView() -> RelayedTerminalView {
        let view = RelayedTerminalView(frame: Self.frame)

        view.config = Config()

        return view
    }

    // MARK: What the tab says

    @Test(arguments: [
        SessionLoss.sessionEnded,
        .unreachable,
        .protocolError,
        .replaced,
        .otherVersion,
        .couldNotStart(.spawn(reason: "its program is not in the app")),
        .connectionLost,
        .noAnswer,
        .couldNotReach(.toolMissing),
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
        (.pathTooLong(bytes: 110), "Its socket's path is too long."),
        (.startFailed(status: 69, message: "hangar-session: a session listens there already"), "The session's program ended with status 69."),
        (.timedOut, "The session's program did not answer in time."),
        (.unreachable(errno: ECONNREFUSED), "The session could not be reached (Connection refused)."),
    ])
    func whyASessionCouldNotBeStartedIsPartOfWhatTheTabSays(error: SessionLaunchError, words: String) {
        let message = SessionLoss.couldNotStart(error).message

        #expect(message.hasPrefix("This tab's session could not be started: "))
        #expect(message.contains(words))
    }

    /// What is about a session on another machine: the machine that was not reached
    /// comes with what ssh said and with where to log in, and the program that is
    /// missing or too old with where to read what to do.
    @Test(arguments: [
        (
            SessionLaunchError.hostNotReached(reason: "ssh: connect to host 192.0.2.1 port 22: Operation timed out"),
            "The machine was not reached (ssh: connect to host 192.0.2.1 port 22: Operation timed out). If ssh has to ask"
        ),
        (.hostNotReached(reason: "Host key verification failed."), "choose Log In… on the machine in the sidebar."),
        (.hostNotReached(reason: ""), "The machine was not reached. If ssh has to ask"),
        (.toolMissing, "hangar-session was not found on the machine."),
        (.toolMissing, "docs/hangar-session-on-linux.md"),
        (.toolNotRunnable, "hangar-session on the machine cannot be run there."),
        (.toolTooOld, "hangar-session on the machine is older than this Hangar needs."),
        (.toolTooOld, "docs/hangar-session-on-linux.md"),
        (.remoteFailed(command: "start", status: 71), "On the machine, hangar-session start ended with status 71."),
    ])
    func whyASessionOnAnotherMachineCouldNotBeStartedOrReachedIsSaid(error: SessionLaunchError, words: String) {
        let notStarted = SessionLoss.couldNotStart(error).message
        let notReached = SessionLoss.couldNotReach(error).message

        #expect(notStarted.hasPrefix("This tab's session could not be started: "))
        #expect(notStarted.contains(words))
        #expect(notStarted.hasSuffix("Choose Reconnect Tab to try again."))

        #expect(notReached.hasPrefix("This tab's session could not be reached: "))
        #expect(notReached.contains(words))
        #expect(notReached.hasSuffix("If it was running, it still is. Choose Reconnect Tab to try again."))
    }

    /// A failure on this Mac is not one that trying again helps with.
    @Test func sessionOnThisMacThatCouldNotBeStartedDoesNotOfferToTryAgain() {
        #expect(!SessionLoss.couldNotStart(.timedOut).message.contains("Reconnect"))
        #expect(!SessionLaunchError.timedOut.isAboutAnotherMachine)
        #expect(SessionLaunchError.toolMissing.isAboutAnotherMachine)
    }

    @Test func wordsOfASessionThatIsOutOfReachSayThatItRunsOn() {
        #expect(SessionLoss.connectionLost.message
            == "The connection to this tab's machine was lost. Its session keeps running there. Choose Reconnect Tab to connect again.")
        #expect(SessionLoss.noAnswer.message
            == "This tab's session does not answer. It is left running. Choose Reconnect Tab to try again.")
    }

    @Test func eachLossHasWordsOfItsOwn() {
        let losses: [SessionLoss] = [
            .sessionEnded, .unreachable, .protocolError, .replaced, .otherVersion, .couldNotStart(.missingExecutable),
            .connectionLost, .noAnswer, .couldNotReach(.toolMissing), .couldNotStart(.toolMissing),
            .couldNotStart(.toolTooOld), .couldNotStart(.toolNotRunnable), .couldNotStart(.hostNotReached(reason: "")),
            .couldNotStart(.remoteFailed(command: "start", status: 71)),
        ]

        #expect(Set(losses.map(\.message)).count == losses.count)
    }

    /// What the person is told to expect of closing the tab: a session that cannot
    /// be spoken to is ended with it, and one that another Hangar shows is left.
    @Test func wordsSayWhatClosingTheTabDoesToTheSession() {
        #expect(SessionLoss.protocolError.message == "This tab's session cannot be spoken to. Closing the tab ends it.")
        #expect(SessionLoss.otherVersion.message
            == "This tab's session speaks another version of Hangar's session protocol. Closing the tab ends it.")
        #expect(SessionLoss.replaced.message == "This tab's session is now shown in another Hangar. Closing this tab leaves it running.")
        #expect(SessionLoss.unreachable.message == "This tab's session could not be reached.")
        #expect(SessionLoss.sessionEnded.message == "This tab's session ended unexpectedly. Close the tab and open a new one.")
    }

    @Test func onlyASessionThatRunsOnUnreachableIsEndedByClosingItsTab() {
        #expect(SessionLoss.protocolError.leavesASessionNobodyCanSpeakTo)
        #expect(SessionLoss.otherVersion.leavesASessionNobodyCanSpeakTo)
        #expect(!SessionLoss.replaced.leavesASessionNobodyCanSpeakTo)
        #expect(!SessionLoss.sessionEnded.leavesASessionNobodyCanSpeakTo)
        #expect(!SessionLoss.unreachable.leavesASessionNobodyCanSpeakTo)
        #expect(!SessionLoss.couldNotStart(.missingExecutable).leavesASessionNobodyCanSpeakTo)
    }

    /// A session on another machine that is out of reach runs on there: closing its
    /// tab has that machine asked to end it, since the tab cannot.
    @Test func sessionThatIsOutOfReachIsOneClosingItsTabTriesToEnd() {
        #expect(SessionLoss.connectionLost.leavesASessionNobodyCanSpeakTo)
        #expect(SessionLoss.noAnswer.leavesASessionNobodyCanSpeakTo)
        #expect(SessionLoss.couldNotReach(.hostNotReached(reason: "")).leavesASessionNobodyCanSpeakTo)
        #expect(!SessionLoss.couldNotStart(.hostNotReached(reason: "")).leavesASessionNobodyCanSpeakTo)
    }

    /// Only two losses say that a session is gone, and so let a new one take its
    /// place at a launch. A machine that was not reached says nothing about its
    /// sessions, and neither does a connection that was lost.
    @Test func onlyAMachineThatAnsweredSaysThatASessionIsGone() {
        let gone: [SessionLoss] = [.unreachable, .sessionEnded]
        let notKnownToBeGone: [SessionLoss] = [
            .couldNotStart(.toolMissing),
            .couldNotReach(.hostNotReached(reason: "")),
            .couldNotReach(.toolMissing),
            .couldNotReach(.toolTooOld),
            .connectionLost,
            .noAnswer,
            .protocolError,
            .replaced,
            .otherVersion,
        ]

        #expect(gone.filter(\.saysTheSessionIsGone) == gone)
        #expect(notKnownToBeGone.filter(\.saysTheSessionIsGone) == [])
    }

    // MARK: What the tab's state is told

    /// The loss is reported once the view has said it, so that whoever follows the
    /// report finds the tab as it is.
    @Test func lossIsReportedAfterTheViewSaidIt() async {
        var reported: [SessionLoss] = []
        var screenWhenReported = ""

        shell.onLoss = { [terminal, self] loss in
            reported.append(loss)
            screenWhenReported = screen(of: terminal)
        }

        session.lose(.replaced)

        await waitUntil { !reported.isEmpty }

        #expect(reported == [.replaced])
        #expect(screenWhenReported.contains(SessionLoss.replaced.message))
    }

    /// A tab without a view reports its loss all the same: its state then asks for
    /// a view to say it in.
    @Test func lossOfATabWithoutAViewIsReportedToo() async {
        var reported: [SessionLoss] = []

        shell.onLoss = { reported.append($0) }

        shell.detach()
        session.emit(.detached)

        await waitUntil { shell.terminal == nil }

        session.lose(.sessionEnded)

        await waitUntil { !reported.isEmpty }

        #expect(reported == [.sessionEnded])
        #expect(shell.terminal == nil)
    }

    /// Everything else the app shows goes through the session. This cannot: the
    /// session is what is gone.
    @Test func messageIsNotSentThroughTheSessionThatIsGone() async {
        let told = session.calls

        session.lose(.sessionEnded)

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

        session.lose(.sessionEnded)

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

        session.lose(.sessionEnded)

        await waitUntil { shell.loss != nil }

        let screen = screen(of: terminal)

        #expect(terminal.terminalInputStateSnapshot()?.isAlternateBuffer == false)
        #expect(terminal.terminalInputStateSnapshot()?.mouseMode == .off)
        #expect(screen.hasPrefix("shown before\n"))
        #expect(screen.contains(SessionLoss.sessionEnded.message))
        #expect(!screen.contains("the editor's screen"))
    }

    /// At a prompt there is no screen to leave. Leaving one all the same would put
    /// the cursor where nothing saved it, and the line over what the tab showed.
    @Test func lineIsWrittenBelowWhatATabAtItsPromptShowed() async {
        session.emit(.appPrinted(bytes("first\r\nsecond\r\nprompt % ")))
        session.lose(.sessionEnded)

        await waitUntil { shell.loss != nil }

        #expect(lines(of: terminal) == ["first", "second", "prompt %", SessionLoss.sessionEnded.message])
    }

    /// A full-screen program can take the screen without saving the cursor, with
    /// `?1047h` or `?47h`. Leaving its screen then puts the cursor at the top, on
    /// what the shell showed before. The line is still one that can be read: what
    /// is below it is erased, and nothing is written across it.
    @Test func lineIsNotWrittenAcrossTheShellsScreenAfterAProgramThatSavedNoCursor() async {
        session.emit(.appPrinted(bytes("first\r\nsecond\r\nthird\r\nprompt % ")))
        session.emit(.appPrinted(bytes("\u{1B}[?1047h\u{1B}[5;1Hthe program's screen")))
        session.emit(.alternateScreenChanged(true))

        await waitUntil { shell.isShowingAlternateScreen }

        #expect(terminal.terminalInputStateSnapshot()?.isAlternateBuffer == true)

        session.lose(.sessionEnded)

        await waitUntil { shell.loss != nil }

        #expect(terminal.terminalInputStateSnapshot()?.isAlternateBuffer == false)
        #expect(lines(of: terminal) == ["first", SessionLoss.sessionEnded.message])
    }

    /// The view is asked whether it shows a full-screen program's screen, and not
    /// what the session last told: here the session never told, and the view is on
    /// that screen all the same.
    @Test func screenOfAFullScreenProgramIsLeftGoingByTheViewItself() async {
        session.emit(.appPrinted(bytes("shown before\r\n")))
        session.emit(.appPrinted(bytes("\u{1B}[?1049hthe editor's screen")))
        session.emit(.titleChanged("fed"))

        var titles = 0

        shell.onTitle = { _ in titles += 1 }

        await waitUntil { titles == 1 }

        #expect(!shell.isShowingAlternateScreen)

        session.lose(.sessionEnded)

        await waitUntil { shell.loss != nil }

        // The cursor is back where the program found it, on the line after what the
        // tab showed, and the line that says what happened starts on the next.
        #expect(terminal.terminalInputStateSnapshot()?.isAlternateBuffer == false)
        #expect(lines(of: terminal) == ["shown before", "", SessionLoss.sessionEnded.message])
    }

    /// A program that draws on the shell's screen has rows of its own below the
    /// cursor, as Claude Code has its input box. The line is not written over them.
    @Test func rowsBelowTheCursorAreErasedBeforeTheLine() async {
        session.emit(.appPrinted(bytes("typed so far\r\n+--------+\r\n| a box  |\r\n+--------+\u{1B}[1;13H")))
        session.lose(.sessionEnded)

        await waitUntil { shell.loss != nil }

        #expect(lines(of: terminal) == ["typed so far", SessionLoss.sessionEnded.message])
    }

    /// A program that hid the cursor never showed it again. The view is asked what
    /// its terminal has, and answers to the session, where the fake keeps it.
    @Test func cursorThatAProgramHidIsShownAgain() async {
        session.emit(.appPrinted(bytes("\u{1B}[?25l")))
        session.lose(.sessionEnded)

        await waitUntil { shell.loss != nil }

        terminal.feed(text: "\u{1B}[?25$p")

        let shown = FakeRelaySession.Call.write(bytes("\u{1B}[?25;1$y"))

        await waitUntil { session.calls.contains(shown) }

        #expect(session.calls.contains(shown))
    }

    @Test func tabWithoutAStatusReportsNoneWhenItsSessionWentAway() async {
        var reports = 0
        var exits = 0

        shell.onProgramStatus = { _ in reports += 1 }
        shell.onExit = { _ in exits += 1 }
        session.lose(.sessionEnded)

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
        session.lose(.sessionEnded)

        try await Task.sleep(for: .milliseconds(100))

        #expect(shell.loss == nil)
        #expect(reports == 1)
        #expect(!screen(of: terminal).contains(SessionLoss.sessionEnded.message))
    }

    // MARK: Views

    /// The paint a fresh view waited for never comes, and the view is let go of
    /// unpainted. A tab without a view reports its loss and takes no view by itself:
    /// whether it gets one to say what happened in, or a new session, is decided by
    /// its state, which then asks.
    @Test func viewThatWaitedForItsPaintIsDroppedAndTheTabGetsOneWhenItIsAskedFor() async {
        var attached = 0
        var reported: [SessionLoss] = []
        let fresh = freshView()

        shell.onAttach = { _, _ in attached += 1 }
        shell.onLoss = { reported.append($0) }
        session.emit(.detached)

        await waitUntil { shell.terminal == nil }

        shell.attach(fresh)
        session.lose(.sessionEnded)

        await waitUntil { !reported.isEmpty }

        #expect(reported == [.sessionEnded])
        #expect(shell.terminal == nil)
        #expect(shell.waiting == nil)
        #expect(attached == 0)

        // What the tab's state asks for when it has learned of the loss.
        let asked = freshView()

        shell.attach(asked)

        #expect(shell.terminal === asked)
        #expect(attached == 1)
        #expect(screen(of: asked).contains(SessionLoss.sessionEnded.message))
        #expect(!screen(of: fresh).contains(SessionLoss.sessionEnded.message))
    }

    /// A tab that finds its session again after a launch has no view, and its
    /// session is gone: it reports that and shows nothing, because a new session
    /// takes the place of the one that is gone.
    @Test func shellWithoutAViewWhoseSessionIsGoneReportsItAndShowsNothing() async {
        var attached = 0
        var reported: [SessionLoss] = []
        let gone = FakeRelaySession()
        let shell = RelayedShell(terminal: nil, session: gone)

        shell.onAttach = { _, _ in attached += 1 }
        shell.onLoss = { reported.append($0) }
        shell.attach(freshView())
        gone.lose(.unreachable)

        await waitUntil { !reported.isEmpty }

        #expect(reported == [.unreachable])
        #expect(shell.terminal == nil)
        #expect(attached == 0)
    }

    /// Reattach on a tab whose session went away while it had no view: the fresh view
    /// takes over at once, and no paint is asked of a session that is gone.
    @Test func viewAttachedAfterTheLossTakesOverATabWithoutAViewAtOnce() async {
        var attached = 0
        let fresh = freshView()

        shell.onAttach = { _, _ in attached += 1 }
        session.emit(.detached)
        session.lose(.sessionEnded)

        await waitUntil { shell.loss != nil }

        let told = session.calls

        #expect(shell.terminal == nil)

        shell.attach(fresh)

        #expect(shell.terminal === fresh)
        #expect(attached == 1)
        #expect(session.calls == told)
        #expect(screen(of: fresh).contains(SessionLoss.sessionEnded.message))
    }

    /// A tab that has a view keeps it, with what the lost session had shown: a fresh
    /// one could only be empty.
    @Test func tabThatHasAViewKeepsItWhenAFreshOneIsAskedForAfterTheLoss() async {
        var letGo = 0
        var attached = 0

        shell.onLetGo = { _ in letGo += 1 }
        shell.onAttach = { _, _ in attached += 1 }
        session.emit(.appPrinted(bytes("shown before")))
        session.lose(.sessionEnded)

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

        shell.onAttach = { _, _ in attached += 1 }
        shell.attach(fresh)
        session.lose(.sessionEnded)

        await waitUntil { shell.loss != nil }

        #expect(shell.terminal === terminal)
        #expect(shell.waiting == nil)
        #expect(attached == 0)
        #expect(screen(of: terminal).contains(SessionLoss.sessionEnded.message))
        #expect(!screen(of: fresh).contains(SessionLoss.sessionEnded.message))
    }

    // MARK: A session that never started

    /// A tab whose session could not be started says why, in the view it has, and
    /// everything it is asked from then on does nothing.
    @Test func tabOfASessionThatCouldNotBeStartedSaysWhy() async {
        let terminal = RelayedTerminalView(frame: Self.frame)
        let lost = SessionClient()
        let shell = RelayedShell(terminal: terminal, session: lost)

        lost.lose(.couldNotStart(.spawn(reason: "its program is not in the app")))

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
