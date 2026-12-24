//
//  CatalogProgramsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The listed programs that come back with their tabs, as the keeper keeps them
/// beside the catalog (`CatalogKeeper+Programs`): served in the test's own process
/// with holders that start nothing (`FakeHolding`), a look at a holder and a
/// process's arguments that the test answers, and a short wait before a program is
/// forgotten.
@Suite(.serialized)
@MainActor
struct CatalogProgramsTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    private static let lazygit = CatalogFacts(directory: "/tmp", executable: "/opt/homebrew/bin/lazygit", pid: 500, atPrompt: false)
    private static let vim = CatalogFacts(directory: "/tmp", executable: "/usr/bin/vim", pid: 600, atPrompt: false)
    private static let prompt = CatalogFacts(directory: "/tmp", executable: "/bin/zsh", pid: 400, atPrompt: true)

    /// What the test says runs in front of the session, and how often a process's
    /// arguments were asked for.
    @MainActor
    private final class Front {
        var facts: CatalogFacts? = CatalogProgramsTests.lazygit
        var arguments: [Int32: [String]] = [500: ["lazygit", "--debug"], 600: ["vim", "lazygit"], 400: ["-zsh"]]
        var reads = 0
        var looks = 0
    }

    @MainActor
    private struct Served {
        let daemon: ServedCatalog
        let peer: CatalogPeer
        let session: String
        let socket: String
        let front: Front

        var keeper: CatalogKeeper {
            daemon.catalog.keeper
        }

        /// The program kept for the session.
        var program: [String]? {
            keeper.reports.programs[session]
        }

        /// What the programs' file says.
        var file: String? {
            FileManager.default.contents(atPath: daemon.place.programs).map { String(decoding: $0, as: UTF8.self) }
        }

        /// Looks at the session as the keeper does once a second while anyone
        /// subscribes.
        func look() {
            keeper.lookAtSessions()
        }

        /// Longer than the wait before a program is forgotten.
        func waitOut() async throws {
            try await Task.sleep(for: keeper.reports.programPause * 4)
        }
    }

    /// A catalog with one session whose holder runs, told the list, and nobody
    /// subscribed.
    private func served(listing programs: [String] = ["lazygit"], in folder: TemporaryFolder? = nil, log: SessionLog = .none) async throws -> Served {
        let daemon = try ServedCatalog(in: folder, log: log)
        let peer = try await daemon.peer()
        let session = UUID().uuidString
        let front = Front()

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: session, in: Self.workspace))
        _ = await peer.ask(.settings(id: 3, CatalogSettings(restorePrograms: programs)))

        let socket = try #require(daemon.kept.session(session)?.socket)
        let keeper = daemon.catalog.keeper

        daemon.fakeHolding?.running[socket] = HolderProcess(pid: 4321, socket: socket, started: 1, executable: "/t/Zutto Agent")
        keeper.reports.programPause = .milliseconds(100)

        keeper.reports.lookAtHolder = { _ in
            front.looks += 1

            return front.facts
        }

        keeper.reports.argumentsOf = { pid in
            front.reads += 1

            return front.arguments[pid]
        }

        return Served(daemon: daemon, peer: peer, session: session, socket: socket, front: front)
    }

    /// A listed program in front of a session is kept with what it was started
    /// with, in memory and in the file, which is the person's alone to read. A
    /// program that is not listed is not kept, also when it names one that is.
    @Test func aListedProgramInFrontIsKeptWithItsArguments() async throws {
        let served = try await served()

        served.front.facts = Self.vim
        served.look()

        #expect(served.program == nil)
        #expect(served.file == nil)

        served.front.facts = Self.lazygit
        served.look()

        #expect(served.program == ["lazygit", "--debug"])
        #expect(served.file == #"{"\#(served.session)":["lazygit","--debug"]}"#)

        let mode = try FileManager.default.attributesOfItem(atPath: served.daemon.place.programs)[.posixPermissions] as? Int

        #expect(mode == 0o600)
        #expect(!FileManager.default.fileExists(atPath: served.daemon.place.programs + ".new"))

        // An interpreter's script is kept with the interpreter in front of it.
        served.front.facts = CatalogFacts(executable: "/usr/bin/python3", pid: 700, atPrompt: false)
        served.front.arguments[700] = ["python3", "tui.py", "two words"]
        _ = await served.peer.ask(.settings(id: 4, CatalogSettings(restorePrograms: ["lazygit", "tui.py"])))
        served.look()

        #expect(served.program == ["python3", "tui.py", "two words"])

        await served.daemon.end()
    }

    /// What a process was started with is read once for it and the program it runs,
    /// not at every look. One that still has its shell's arguments, the shell's
    /// child a moment before it runs its program, is asked again at every look.
    @Test func argumentsAreReadOnceForAProcess() async throws {
        let served = try await served()

        served.front.facts = CatalogFacts(executable: "/bin/zsh", pid: 500, atPrompt: false)
        served.front.arguments[500] = ["-zsh"]
        served.look()
        served.look()

        #expect(served.front.reads == 2)
        #expect(served.program == nil)

        served.front.facts = Self.lazygit
        served.front.arguments[500] = ["lazygit", "--debug"]
        served.look()
        served.look()
        served.look()

        #expect(served.front.reads == 3)
        #expect(served.program == ["lazygit", "--debug"])

        // Another program that is not listed is read once too.
        served.front.facts = Self.vim
        served.look()
        served.look()

        #expect(served.front.reads == 4)

        // A session that runs no listed program, with nothing listed, is not read.
        _ = await served.peer.ask(.settings(id: 4, CatalogSettings(restorePrograms: [])))
        served.keeper.reports.programs = [:]
        served.look()

        #expect(served.front.reads == 4)

        await served.daemon.end()
    }

    /// A listed program whose arguments are not kept is said in the log once for its
    /// process, by its name and without them.
    @Test func argumentsThatAreNotKeptAreSaidInTheLogWithoutThem() async throws {
        let lines = LogLines()
        let served = try await served(log: lines.log)

        served.front.arguments[500] = ["lazygit", "--path", #"C:\repo"#]
        served.look()
        served.look()

        #expect(served.program == nil)
        #expect(lines.lines.filter { $0.contains("runs lazygit with arguments that are not kept") }.count == 1)
        #expect(!lines.lines.contains { $0.contains("repo") || $0.contains("--path") })

        // A program that is not listed is nothing to say.
        served.front.facts = Self.vim
        served.look()

        #expect(lines.lines.filter { $0.contains("not kept") }.count == 1)

        await served.daemon.end()
    }

    /// A process in front that the system says nothing of is not the program: behind
    /// another user's, as `sudo`, a program that was quit is forgotten as behind any
    /// other, and the process is asked again at every look.
    @Test func aProgramIsForgottenBehindAProcessTheSystemSaysNothingOf() async throws {
        let served = try await served()

        served.look()

        let reads = served.front.reads

        served.front.facts = CatalogFacts(directory: "/tmp", executable: "/usr/bin/sudo", pid: 900, atPrompt: false)
        served.look()
        served.look()

        #expect(served.front.reads == reads + 2)
        #expect(served.keeper.reports.programLeaving[served.session] != nil)
        #expect(served.program == ["lazygit", "--debug"])

        await waitUntil { served.program == nil }

        #expect(served.file == "{}")

        await served.daemon.end()
    }

    @Test func aProgramIsForgottenOnceItsShellWaitedAtThePrompt() async throws {
        let served = try await served()

        served.look()
        served.front.facts = Self.prompt
        served.look()

        // Not at once: a new shell is at its prompt until its line is typed.
        #expect(served.program == ["lazygit", "--debug"])

        await waitUntil { served.program == nil }

        #expect(served.program == nil)
        #expect(served.file == "{}")
        #expect(served.keeper.reports.programLeaving.isEmpty)

        await served.daemon.end()
    }

    @Test func aProgramIsForgottenOnceAnotherProgramIsInFront() async throws {
        let served = try await served()

        served.look()
        served.front.facts = Self.vim
        served.look()

        #expect(served.program == ["lazygit", "--debug"])

        await waitUntil { served.program == nil }

        #expect(served.file == "{}")

        await served.daemon.end()
    }

    /// A program that is in front again before the wait is over stays: at a look,
    /// which ends the wait, and without one, as when nobody subscribes, at the fresh
    /// look the wait ends with.
    @Test func aProgramThatIsBackInFrontIsNotForgotten() async throws {
        let served = try await served()

        served.look()
        served.front.facts = Self.prompt
        served.look()

        #expect(served.keeper.reports.programLeaving[served.session] != nil)

        served.front.facts = Self.lazygit
        served.look()

        #expect(served.keeper.reports.programLeaving.isEmpty)

        served.front.facts = Self.prompt
        served.look()
        served.front.facts = Self.lazygit

        try await served.waitOut()

        #expect(served.program == ["lazygit", "--debug"])
        #expect(served.file == #"{"\#(served.session)":["lazygit","--debug"]}"#)
        #expect(served.keeper.reports.programLeaving.isEmpty)

        await served.daemon.end()
    }

    /// What cannot be told is no sign that the program is over: a holder that is
    /// gone or being ended and a shell that cannot be read start no wait, and a wait
    /// that ends on one forgets nothing.
    @Test func nothingIsForgottenWhileItCannotBeTold() async throws {
        let served = try await served()
        let holder = served.daemon.fakeHolding?.running[served.socket]

        served.look()
        served.daemon.fakeHolding?.running[served.socket] = nil
        served.look()

        #expect(served.keeper.reports.programLeaving.isEmpty)

        served.daemon.fakeHolding?.running[served.socket] = holder
        served.front.facts = CatalogFacts(directory: "/tmp")
        served.look()

        #expect(served.keeper.reports.programLeaving.isEmpty)

        served.front.facts = Self.prompt
        served.look()
        served.front.facts = nil

        try await served.waitOut()

        #expect(served.program == ["lazygit", "--debug"])

        await served.daemon.end()
    }

    /// A session's end keeps its program, whatever its shell was at a moment before:
    /// the wait is given up with the end, and nothing is noted of a session that
    /// does not run.
    @Test func nothingIsForgottenOfASessionThatEnded() async throws {
        let served = try await served()

        served.look()
        served.front.facts = Self.prompt
        served.look()

        var changed = served.daemon.kept
        let ended = changed.end(session: served.session, because: .lost)
        let event = try #require(ended)

        #expect(served.keeper.commit(changed, events: [event]))
        #expect(served.keeper.reports.programLeaving.isEmpty)

        served.look()

        try await served.waitOut()

        #expect(served.program == ["lazygit", "--debug"])
        #expect(served.file == #"{"\#(served.session)":["lazygit","--debug"]}"#)

        await served.daemon.end()
    }

    /// An agent that ends while a wait is on its way forgets nothing, in the file
    /// either: its programs' shells are at their prompts a moment before a Mac
    /// shuts down.
    @Test func nothingIsForgottenByAnAgentThatClosed() async throws {
        let served = try await served()

        served.look()
        served.front.facts = Self.prompt
        served.look()
        served.keeper.close()

        #expect(served.keeper.reports.programLeaving.isEmpty)

        try await served.waitOut()

        #expect(served.file == #"{"\#(served.session)":["lazygit","--debug"]}"#)

        await served.daemon.end()
    }

    /// While nobody subscribes, no session is looked at, but one that has a program
    /// kept when its holder says that its shell is at its prompt: the program is then
    /// forgotten as at any look, and a session without one is still not looked at.
    @Test func aPromptSignalHasAProgramNoticedWhileNobodySubscribes() async throws {
        let served = try await served()

        #expect(!served.keeper.reports.factsWatcher.isWatching)

        served.front.facts = Self.prompt
        served.keeper.heard(.directoryReported, on: served.socket)

        #expect(served.front.looks == 0)

        served.front.facts = Self.lazygit
        served.look()

        #expect(served.program == ["lazygit", "--debug"])

        let looks = served.front.looks

        served.front.facts = Self.prompt
        served.keeper.heard(.directoryReported, on: served.socket)

        #expect(served.front.looks == looks + 1)
        #expect(served.peer.events.allSatisfy { $0.event != CatalogEvent.factsWord })

        await waitUntil { served.program == nil }

        #expect(served.file == "{}")

        await served.daemon.end()
    }

    /// A new shell is at its prompt until its line is typed, at the last chance at
    /// the latest: the program must still be kept then.
    @Test func theWaitIsLongerThanALinesLastChance() {
        #expect(SessionReports().programPause >= ShellTyping.lastChance * 2)
    }

    @Test func aClosedSessionsProgramIsGoneFromTheFile() async throws {
        let served = try await served()

        served.look()
        served.front.facts = Self.prompt
        served.look()

        #expect(await served.peer.ask(.close(id: 5, session: served.session))?.status == SessionExitStatus.done)

        #expect(served.keeper.reports.programs.isEmpty)
        #expect(served.keeper.reports.programsSeen.isEmpty)
        #expect(served.keeper.reports.programLeaving.isEmpty)
        #expect(served.file == "{}")

        await served.daemon.end()
    }

    /// A file that cannot be written is said in the log, and takes nothing from what
    /// is kept in memory: the next change writes it all.
    @Test func aFileThatCannotBeWrittenIsSaidAndWrittenAtTheNextChange() async throws {
        let lines = LogLines()
        let served = try await served(log: lines.log)
        let inTheWay = served.daemon.place.programs + ".new"

        // A folder where the file is written before it is renamed.
        try FileManager.default.createDirectory(atPath: inTheWay, withIntermediateDirectories: false)
        served.look()

        #expect(served.program == ["lazygit", "--debug"])
        #expect(served.file == nil)
        #expect(lines.errors.filter { $0.contains("were not kept") }.count == 1)
        #expect(!lines.lines.contains { $0.contains("--debug") })

        try FileManager.default.removeItem(atPath: inTheWay)
        served.front.facts = CatalogFacts(directory: "/tmp", executable: "/opt/homebrew/bin/lazygit", pid: 501, atPrompt: false)
        served.front.arguments[501] = ["lazygit"]
        served.look()

        #expect(served.file == #"{"\#(served.session)":["lazygit"]}"#)

        await served.daemon.end()
    }

    /// The next agent reads the programs of the sessions the catalog has, and writes
    /// the file anew without those of a session that is gone, so that their arguments
    /// do not stay on the disk; a file that cannot be read is none, and is written
    /// anew with the next program.
    @Test func aFileThatCannotBeReadIsNoPrograms() async throws {
        let folder = try TemporaryFolder()
        let first = try await served(in: folder)
        let place = first.daemon.place

        first.look()
        await first.daemon.end()

        let gone = UUID().uuidString

        try Data(#"{"\#(first.session)":["lazygit","--debug"],"\#(gone)":["btop"]}"#.utf8).write(to: URL(fileURLWithPath: place.programs))

        let next = try ServedCatalog(in: folder)

        #expect(next.catalog.keeper.reports.programs == [first.session: ["lazygit", "--debug"]])
        #expect(try String(contentsOfFile: place.programs, encoding: .utf8) == #"{"\#(first.session)":["lazygit","--debug"]}"#)

        await next.end()

        for unreadable in ["not json", #"{"\#(first.session)":"lazygit"}"#, "[]"] {
            try Data(unreadable.utf8).write(to: URL(fileURLWithPath: place.programs))

            let later = try ServedCatalog(in: folder)

            #expect(later.catalog.keeper.reports.programs.isEmpty, "\(unreadable)")

            await later.end()
        }
    }

    /// Claude Code has a setting and a way back of its own: it is never kept here,
    /// whatever a Zutto lists.
    @Test func claudeCodeIsNeverKept() async throws {
        let served = try await served(listing: ["claude", "lazygit"])

        #expect(served.keeper.settings.restoredPrograms == ["lazygit"])

        served.front.facts = CatalogFacts(executable: "/Users/me/.local/bin/claude", pid: 800, atPrompt: false)
        served.front.arguments[800] = ["claude", "--resume", "11111111-2222-4333-8444-555566667777"]
        served.look()

        #expect(served.front.reads == 1)
        #expect(served.program == nil)
        #expect(served.file == nil)

        await served.daemon.end()
    }

    /// With another list, what is in front of a session is read anew: a program
    /// that is listed now is kept, and one taken off the list is forgotten.
    @Test func aChangedListHasTheProgramsLookedAtAgain() async throws {
        let served = try await served(listing: ["btop"])

        served.look()
        served.look()

        #expect(served.front.reads == 1)
        #expect(served.program == nil)

        _ = await served.peer.ask(.settings(id: 4, CatalogSettings(restorePrograms: ["btop", "lazygit"])))
        served.look()

        #expect(served.front.reads == 2)
        #expect(served.program == ["lazygit", "--debug"])

        // The same list again reads nothing.
        _ = await served.peer.ask(.settings(id: 5, CatalogSettings(restorePrograms: ["btop", "lazygit"])))
        served.look()

        #expect(served.front.reads == 2)

        _ = await served.peer.ask(.settings(id: 6, CatalogSettings(restorePrograms: ["btop"])))
        served.look()

        #expect(served.front.reads == 3)

        await waitUntil { served.program == nil }

        #expect(served.file == "{}")

        await served.daemon.end()
    }
}
