//
//  RealTabTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// An open tab for real: the engine's public interface against a session of Zutto's
/// own agent, built from this checkout, behind an `sshd` of the test's own on
/// 127.0.0.1. The session runs a real shell, and the test types into it and reads
/// what it prints. Only the view is missing: each attach's shell reads the session
/// without one (`HeadlessTerminals`), with the size first and the paint then, as the
/// phone's does.
///
/// They run only when `ZUTTO_ENGINE_AGENT` names the program to test with, and say
/// that they were left out otherwise.
@MainActor
@Suite(.serialized, .enabled(if: RealAgent.program != nil, "ZUTTO_ENGINE_AGENT names no zutto-session to test against"), .timeLimit(.minutes(4)))
struct RealTabTests {
    private let made: RealAgent
    private let terminals = HeadlessTerminals()

    /// What a session runs: a shell with a prompt of its own, which says nothing of
    /// the person's setup.
    private static let shell = """
        #!/bin/sh
        export PS1='ready> '
        export HISTFILE=/dev/null
        cd /tmp
        exec /bin/sh -i

        """

    /// A clock: it prints every second, and writes its terminal's size into the
    /// file it is named each time the size changes. It ends when a file of that
    /// name with `.stop` after it is there: whether a shell's script ends at
    /// Control-C is the shell's own, and this one's did not once in ten runs under
    /// load, with the key echoed by its terminal.
    private static let clock = """
        #!/bin/sh
        trap 'stty size >> "$1"' WINCH
        trap 'exit 130' INT
        while [ ! -e "$1.stop" ]; do
            echo "tick-$SECONDS"
            sleep 1 &
            wait $!
        done

        """

    init() async throws {
        // A session that says nothing is given up after two tries of two seconds.
        var times = TabTimes()

        times.hello = .seconds(2)
        made = try await RealAgent(sessions: Self.shell, tabTimes: times)
    }

    private var machine: Machine {
        made.machine
    }

    /// Connects, has another Zutto open a workspace with a tab, and hands back the
    /// tab's terminal with the session's id.
    private func tab() async throws -> (terminal: TabTerminal, session: String, other: RemoteAgentChannel) {
        try await made.connect()

        let other = try await made.anotherZutto()
        let workspace = UUID().uuidString
        let session = UUID().uuidString

        other.channel.send(.create(id: 1, CatalogWorkspace(id: workspace, number: 1, name: "Work")))
        other.channel.send(.create(id: 2, session: session, in: workspace, name: "shell"))

        #expect(await made.eventually { machine.workspaces?.first?.tabs.count == 1 })

        let tab = try #require(machine.workspaces?.first?.tabs.first)

        return (made.store.terminal(for: tab.id), session, other.channel)
    }

    /// The network worked all along: nothing was told as in doubt, whatever was
    /// typed and however soon the session printed after it. The run says so, so
    /// that it can be counted.
    private func nothingWasToldAsInDoubt(_ test: String = #function, sourceLocation: SourceLocation = #_sourceLocation) {
        let doubts = made.store.state.tab.doubts

        print("doubts on a network that works, \(test): \(doubts.count)")
        #expect(doubts.isEmpty, "\(doubts)", sourceLocation: sourceLocation)
    }

    /// What the newest attach's session printed.
    private var printed: String {
        terminals.newest?.printed ?? ""
    }

    private func prints(_ words: String, within limit: Duration = .seconds(20)) async -> Bool {
        await made.eventually(within: limit) { printed.contains(words) }
    }

    /// Opens, types, sends a message, and resizes: what the shell answers is read,
    /// and the session has the size it was told before its paint, and then each
    /// size the view takes.
    @Test func aTabOpensIsTypedIntoAndResized() async throws {
        let (terminal, _, other) = try await tab()

        #expect(terminal.cover == .opening(isSlow: false))
        #expect(!terminal.type("too early"))

        terminal.appeared(in: 1, shownBy: terminals)

        #expect(await made.eventually { terminal.cover == nil })
        #expect(terminal.takesInput)
        #expect(terminal.hasPicture)
        #expect(terminal.grid == TerminalGrid(columns: 57, rows: 19))
        #expect(await prints("ready> "))
        #expect(!printed.contains("too early"))

        // Typed key by key, and a message as one paste with Return.
        for character in "echo typed-$((6*7))" {
            #expect(terminal.press(.character(character)))
        }

        #expect(terminal.press(.enter))
        #expect(await prints("typed-42"))

        #expect(terminal.send("echo sent-$((7*7))"))
        #expect(await prints("sent-49"))

        // The size it was told before the paint is the session's.
        #expect(terminal.send("stty size"))
        #expect(await prints("19 57"))

        // Resized, as by a rotation and by the keyboard.
        let shell = try #require(terminals.newest)

        shell.resize(columns: 101, rows: 7)
        #expect(terminal.grid == TerminalGrid(columns: 101, rows: 7))
        #expect(terminal.send("stty size"))
        #expect(await prints("7 101"))

        shell.resize(columns: 53, rows: 45)
        #expect(terminal.send("stty size"))
        #expect(await prints("45 53"))

        // Control-C under a program that prints without end.
        #expect(terminal.send("yes"))
        #expect(await prints("y\r\ny\r\ny"))
        #expect(terminal.press(.character("c"), with: .control))
        #expect(terminal.send("echo stopped-$((8*8))"))
        #expect(await prints("stopped-64"))

        #expect(terminal.refusedInputs == 1)
        #expect(terminal.doubtfulInput == nil)

        nothingWasToldAsInDoubt()
        other.disconnect()
        await made.end()
    }

    /// A program that uses the whole screen, and a clock that prints every second:
    /// the app is left and comes back. The session is told close, no connection of
    /// the phone is left on the machine, typing is refused meanwhile, and the return
    /// has a fresh attach painted in the size it had: the program's screen is there,
    /// the clock goes on, and the session was not resized by the way out.
    @Test func leavingAndReturningKeepsTheSessionAndItsSize() async throws {
        let (terminal, _, other) = try await tab()

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await made.eventually { terminal.cover == nil })
        #expect(await prints("ready> "))

        // A clock that prints every second and notes every change of its size, as a
        // program that draws the whole screen would redraw for each.
        let folder = FileManager.default.temporaryDirectory.appending(path: "zutto-clock-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)

        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        let script = folder.appending(path: "clock.sh")
        let sizes = folder.appending(path: "sizes")

        try Self.clock.write(to: script, atomically: false, encoding: .utf8)

        func changesOfSize() -> [String] {
            ((try? String(contentsOf: sizes, encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline).map(String.init)
        }

        #expect(terminal.send("sh \(script.path) \(sizes.path)"))
        #expect(await prints("tick-"))

        // It does note one: the view's bounds change, and change back.
        let shown = try #require(terminals.newest)

        shown.resize(columns: 60, rows: 20)
        #expect(await made.eventually { changesOfSize() == ["20 60"] })
        shown.resize(columns: 57, rows: 19)
        #expect(await made.eventually { changesOfSize() == ["20 60", "19 57"] })

        let first = try #require(terminals.newest)
        let logins = made.sshd.logins

        made.store.enteredBackground()

        #expect(terminal.cover == .reconnecting(nil))
        #expect(terminal.hasPicture)
        #expect(!terminal.takesInput)
        #expect(!terminal.type("lost"))
        #expect(await made.eventually { made.sshd.connections.isEmpty })

        let ticksBefore = first.printed.components(separatedBy: "tick-").count
        try await Task.sleep(for: .seconds(3))

        // Nothing arrives while the app is away.
        #expect(first.printed.components(separatedBy: "tick-").count == ticksBefore)

        made.store.becameActive()

        #expect(await made.eventually { terminal.cover == nil })

        let fresh = try #require(terminals.newest)

        #expect(fresh !== first)
        #expect(first.isDiscarded)
        #expect(fresh.paints.count == 1)
        #expect(made.sshd.logins == logins + 1)

        // The paint has what was printed while the app was away, and the clock goes on.
        #expect(fresh.printed.components(separatedBy: "tick-").count > 3)

        let painted = fresh.printed.count

        #expect(await made.eventually { fresh.printed.count > painted && fresh.printed.dropFirst(painted).contains("tick-") })

        // The session was not resized by the way out or back, while the clock watched.
        try await Task.sleep(for: .seconds(2))
        #expect(changesOfSize() == ["20 60", "19 57"])

        // Typing works: Control-C arrives, which the session's terminal echoes, and
        // nothing typed while it was refused does.
        #expect(terminal.press(.character("c"), with: .control))
        #expect(await prints("^C"))
        try Data().write(to: sizes.appendingPathExtension("stop"))
        #expect(terminal.send("echo back-$((9*9))"))
        #expect(await prints("back-81"))
        #expect(!printed.contains("lost"))
        #expect(changesOfSize() == ["20 60", "19 57"])
        #expect(terminal.send("stty size"))
        #expect(await prints("19 57"))

        // A program that has the whole screen is painted as such after a return.
        #expect(terminal.send("less /etc/services"))
        #expect(await made.eventually { fresh.printed.contains("\u{1B}[?1049h") })

        made.store.enteredBackground()
        #expect(await made.eventually { made.sshd.connections.isEmpty })
        made.store.becameActive()
        #expect(await made.eventually { terminal.cover == nil })

        let again = try #require(terminals.newest)

        #expect(again !== fresh)
        #expect(again.paints.last?.isShowingAlternateScreen == true)
        #expect(terminal.press(.character("q")))
        #expect(terminal.send("echo left-$((3*3))"))
        #expect(await prints("left-9"))

        nothingWasToldAsInDoubt()
        other.disconnect()
        await made.end()
    }

    /// A second phone opens the same tab: nothing is taken without the person's
    /// tap, either way.
    @Test func aTabIsTakenOverAndTakenBackOnlyByThePersonsTap() async throws {
        let (terminal, _, other) = try await tab()

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await made.eventually { terminal.cover == nil })
        #expect(await prints("ready> "))

        let theirs = HeadlessTerminals()
        let second = try await made.anotherPhone()
        let tab = try #require(second.machine.workspaces?.first?.tabs.first)
        let their = second.store.terminal(for: tab.id)

        // Opening it there takes nothing: the session refuses, and the tab says so.
        their.appeared(in: 1, shownBy: theirs)

        #expect(await made.eventually { their.cover == .shownElsewhere })
        #expect(terminal.cover == nil)
        #expect(terminal.send("echo still-mine-$((2*5))"))
        #expect(await prints("still-mine-10"))

        // Their tap takes it, and it is covered here. Nothing here takes it back by itself.
        their.showHere()

        #expect(await made.eventually { their.cover == nil })
        #expect(await made.eventually { terminal.cover == .shownElsewhere })
        #expect(!terminal.takesInput)
        #expect(!terminal.type("not mine"))

        let attaches = made.store.state.tab.attaches

        terminal.tryAgain()
        try await Task.sleep(for: .seconds(2))

        #expect(made.store.state.tab.attaches == attaches)
        #expect(terminal.cover == .shownElsewhere)
        #expect(their.cover == nil)
        #expect(their.send("echo theirs-$((3*5))"))
        #expect(await made.eventually { theirs.newest?.printed.contains("theirs-15") == true })

        // The tap here takes it back, and it is covered there.
        terminal.showHere()

        #expect(await made.eventually { terminal.cover == nil })
        #expect(await made.eventually { their.cover == .shownElsewhere })
        #expect(terminal.send("echo mine-again-$((4*5))"))
        #expect(await prints("mine-again-20"))
        #expect(!printed.contains("not mine"))

        // Once this one lets go, theirs is free and attaches again, taking nothing.
        terminal.disappeared(from: 1)

        #expect(await made.eventually { their.cover == nil })

        nothingWasToldAsInDoubt()
        other.disconnect()
        await made.end()
    }

    /// A session whose holder is killed is covered as ended, and stays so until the
    /// person starts it again; a shell that is left with `exit` closes its tab,
    /// which is gone.
    @Test func aSessionThatEndsIsCoveredAndStartedAgainAndOneThatIsClosedIsGone() async throws {
        let (terminal, session, other) = try await tab()

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await made.eventually { terminal.cover == nil })
        #expect(await prints("ready> "))

        let holders = made.holders(of: session)

        #expect(holders.count == 1)

        for holder in holders {
            kill(holder, SIGKILL)
        }

        #expect(await made.eventually { terminal.cover == .ended(.lost) })
        #expect(!terminal.takesInput)

        // It stays so.
        terminal.tryAgain()
        try await Task.sleep(for: .seconds(1))
        #expect(terminal.cover == .ended(.lost))

        terminal.startAgain()

        #expect(await made.eventually { terminal.cover == nil })
        #expect(await prints("ready> "))
        #expect(terminal.send("echo anew-$((5*5))"))
        #expect(await prints("anew-25"))

        // Its shell ran for more than a second, so leaving it closes the tab.
        try await Task.sleep(for: .seconds(1))
        #expect(terminal.send("exit"))

        #expect(await made.eventually { terminal.cover == .gone }, "the cover is \(String(describing: terminal.cover)), the tab \(String(describing: made.store.tab(terminal.id)?.phase)), the attachment \(String(describing: made.store.state.tab.open?.attachment))")
        #expect(made.store.tab(terminal.id) == nil)
        #expect(!terminal.type("x"))

        nothingWasToldAsInDoubt()
        other.disconnect()
        await made.end()
    }

    /// A session that is stopped takes a connection and says nothing: the tab says
    /// so after two tries, the list goes on, and trying again attaches once it runs.
    @Test func aSessionThatSaysNothingIsAFailureAndTheListGoesOn() async throws {
        let (terminal, session, other) = try await tab()
        let holders = made.holders(of: session)

        #expect(holders.count == 1)

        for holder in holders {
            kill(holder, SIGSTOP)
        }

        terminal.appeared(in: 1, shownBy: terminals)

        #expect(await made.eventually(within: .seconds(30)) { terminal.cover == .failed(TerminalFailure(.noAnswer)) })
        #expect(made.store.state.tab.attaches == 2)
        #expect(machine.standing == .connected)

        // The list goes on: another Zutto's change shows.
        other.send(.rename(id: 3, session: session, to: "stopped"))
        #expect(await made.eventually { made.store.tab(terminal.id)?.label == "stopped" })

        for holder in holders {
            kill(holder, SIGCONT)
        }

        terminal.tryAgain()

        #expect(await made.eventually { terminal.cover == nil })
        #expect(terminal.send("echo awake-$((6*6))"))
        #expect(await prints("awake-36"))

        nothingWasToldAsInDoubt()
        other.disconnect()
        await made.end()
    }

    /// The machine's connection dies under an attached tab, as when the network goes
    /// or the machine restarts its server: the terminal is covered and refuses what
    /// is typed, and the tab comes back by itself in a fresh view of the same
    /// session, into which nothing arrives that was refused.
    @Test func aLinkThatDiesUnderAnAttachedTabIsTakenUpAgain() async throws {
        let (terminal, _, other) = try await tab()

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await made.eventually { terminal.cover == nil })
        #expect(await prints("ready> "))
        #expect(terminal.send("echo before-$((2*3))"))
        #expect(await prints("before-6"))

        let first = try #require(terminals.newest)
        let attaches = made.store.state.tab.attaches

        made.sshd.signalConnections(SIGKILL)

        #expect(await made.eventually { terminal.cover != nil })
        #expect(!terminal.takesInput)

        let refused = terminal.refusedInputs

        #expect(!terminal.type("echo refused-$((5*5))\n"))
        #expect(terminal.refusedInputs == refused + 1)
        #expect(terminal.hasPicture)

        #expect(await made.eventually(within: .seconds(60)) { terminal.cover == nil })

        let fresh = try #require(terminals.newest)

        #expect(fresh !== first)
        #expect(made.store.state.tab.attaches > attaches)
        #expect(machine.standing == .connected)

        // The same session: what it ran before is in its picture.
        #expect(fresh.printed.contains("before-6"))
        #expect(terminal.send("echo after-$((6*6))"))
        #expect(await prints("after-36"))
        #expect(!fresh.printed.contains("refused-25"))

        other.disconnect()
        await made.end()
    }

    /// The most natural thing to do with a terminal that froze: typed, nothing
    /// echoes, back to the list. The machine's SSH server stands still, so its
    /// system takes what was typed, and the machine does not say how the closed
    /// attach ended: the link has to prove itself at once. It does not, and is
    /// given up, and only then is what was typed told as in doubt. When the server
    /// runs on, a second after that, nothing of what was typed reaches the session:
    /// without the proof the link would still be there then, and the command would
    /// run.
    @Test func typedIntoAMachineThatStandsStillThenBackToTheListNothingArrivesLater() async throws {
        let (terminal, _, other) = try await tab()

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await made.eventually { terminal.cover == nil })
        #expect(await prints("ready> "))

        let file = "/tmp/zutto-engine-still-\(UUID().uuidString.prefix(8))"

        defer {
            try? FileManager.default.removeItem(atPath: file)
        }

        let stood = made.sshd.connections

        #expect(!stood.isEmpty)
        made.sshd.signalConnections(SIGSTOP)

        let typedAt = ContinuousClock.now

        #expect(terminal.type("echo late > \(file)\n"))
        terminal.disappeared(from: 1)

        // The machine has two seconds to say how the attach ended, and says nothing;
        // its link then has three to prove itself, and does not. Nothing is told
        // before that.
        #expect(await made.eventually(within: .seconds(15)) { terminal.doubtfulInput == .keys })

        let toldAfter = ContinuousClock.now - typedAt
        let least = TabTimes().ending + ConnectionTimes().proof

        #expect(toldAfter >= least - .milliseconds(200), "the doubt was told after \(toldAfter), while the link still proved itself")
        #expect(toldAfter < least + .seconds(2), "the doubt was told after \(toldAfter)")
        print("timing: typed into a machine that stood still for good, the doubt was told after \(toldAfter)")

        // The machine stands still a second longer.
        try await Task.sleep(for: .seconds(1))

        for process in stood {
            kill(process, SIGCONT)
        }

        // The server read all of it and ended, with the program that carried the
        // attach: nothing is left there that could still hand on what was typed.
        #expect(await made.eventually { stood.allSatisfy { kill($0, 0) != 0 } })

        try await Task.sleep(for: .seconds(1))

        #expect(!FileManager.default.fileExists(atPath: file), "what was typed arrived \(ContinuousClock.now - typedAt) after it was typed")

        // The session is as it was: opened again, its screen has nothing of it, and takes what is typed now.
        #expect(await made.eventually(within: .seconds(60)) { machine.standing == .connected })

        terminal.appeared(in: 1, shownBy: terminals)

        #expect(await made.eventually(within: .seconds(30)) { terminal.cover == nil })
        #expect(terminal.doubtfulInput == .keys)
        #expect(!printed.contains("zutto-engine-still"))

        terminal.doubtfulInput = nil

        #expect(terminal.send("echo now-$((7*6))"))
        #expect(await prints("now-42"))

        other.disconnect()
        await made.end()
    }

    /// A machine that only stood still for a moment: typed, nothing echoes, back to
    /// the list, and the SSH server runs on so many milliseconds after the screen
    /// was closed. Within the two seconds the machine has to say how the closed
    /// attach ended, it says so in time. After them the link proves itself when the
    /// server runs on, within its three seconds, and the machine says the attach's
    /// end right behind that. Either way what was typed arrived: nothing is told as
    /// in doubt, neither meanwhile nor later, and whoever would have sent it again
    /// would have sent it twice. The link is the one it was.
    @Test(arguments: [500, 2500, 3500])
    func typedIntoAMachineThatStandsStillForAMomentThenBackToTheListNothingIsInDoubt(pause: Int) async throws {
        let (terminal, _, other) = try await tab()

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await made.eventually { terminal.cover == nil })
        #expect(await prints("ready> "))

        let file = "/tmp/zutto-engine-moment-\(UUID().uuidString.prefix(8))"

        defer {
            try? FileManager.default.removeItem(atPath: file)
        }

        let logins = made.sshd.logins
        let stood = made.sshd.connections

        #expect(!stood.isEmpty)
        made.sshd.signalConnections(SIGSTOP)

        let typedAt = ContinuousClock.now

        #expect(terminal.type("echo soon > \(file)\n"))
        terminal.disappeared(from: 1)

        // Sooner than the machine has to say how the attach ended and its link to
        // prove itself behind that, by a second and a half: the closed attach's own
        // channel is cut off then too (`SSHLimits.closing`), and a Mac that is busy
        // sleeps longer than it was asked to.
        #expect(.milliseconds(pause) <= TabTimes().ending + ConnectionTimes().proof - .milliseconds(1500))
        try await Task.sleep(for: .milliseconds(pause))

        #expect(terminal.doubtfulInput == nil, "a doubt was told while the link still proved itself")

        for process in stood {
            kill(process, SIGCONT)
        }

        #expect(await made.eventually { FileManager.default.fileExists(atPath: file) })
        print("timing: typed into a machine that stood still for \(pause) ms behind the closed screen: it arrived \(ContinuousClock.now - typedAt) after it was typed")

        // Longer than every wait there is for the machine's word.
        try await Task.sleep(for: TabTimes().ending + ConnectionTimes().proof)

        #expect(terminal.doubtfulInput == nil)
        #expect(machine.standing == .connected)
        #expect(made.sshd.logins == logins, "the link was made anew")

        // Opened again, the session has it, once, and takes what is typed now.
        terminal.appeared(in: 1, shownBy: terminals)

        #expect(await made.eventually(within: .seconds(30)) { terminal.cover == nil })
        #expect(terminal.doubtfulInput == nil)
        #expect(terminal.send("echo now-$((7*6))"))
        #expect(await prints("now-42"))
        #expect(made.sshd.logins == logins, "the link was made anew")

        other.disconnect()
        await made.end()
    }

    /// Typed into a program that prints nothing, and the app is left at once: the
    /// session got it, the machine says that its side of the closed attach ended the
    /// ordinary way, and so it is not told as in doubt.
    @Test func whatAQuietProgramGotBeforeTheAppWasLeftIsNotInDoubt() async throws {
        let (terminal, _, other) = try await tab()

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await made.eventually { terminal.cover == nil })
        #expect(await prints("ready> "))

        let file = "/tmp/zutto-engine-quiet-\(UUID().uuidString.prefix(8))"

        defer {
            try? FileManager.default.removeItem(atPath: file)
        }

        #expect(terminal.send("stty -echo; cat > \(file); echo back-$((6*7))"))
        try await Task.sleep(for: .seconds(2))

        let before = printed.count

        #expect(terminal.type("quiet words\n"))
        made.store.enteredBackground()

        #expect(terminal.cover == .reconnecting(nil))
        #expect(await made.eventually { (try? String(contentsOfFile: file, encoding: .utf8)) == "quiet words\n" })

        // Longer than the machine is given to say how its side ended.
        try await Task.sleep(for: .seconds(4))

        #expect(printed.count == before)
        #expect(terminal.doubtfulInput == nil)

        nothingWasToldAsInDoubt()
        other.disconnect()
        await made.end()
    }
}
#endif
