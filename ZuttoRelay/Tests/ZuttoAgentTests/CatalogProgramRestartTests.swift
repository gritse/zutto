//
//  CatalogProgramRestartTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The line that starts a session's listed program again, typed into its new shell
/// in each of the three ways a session is started again (`CatalogKeeper+Programs`,
/// `CatalogKeeper.lineThatBringsBack`): served in the test's own process with holders
/// that start nothing (`FakeHolding`), whose shells say what they were handed.
@Suite(.serialized)
@MainActor
struct CatalogProgramRestartTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"
    private static let claude = "11111111-2222-4333-8444-555566667777"

    /// Sessions that run, each in a folder of its own, with the list told and a
    /// tracker that resumes a session's Claude Code session when it has one.
    @MainActor
    private struct Served {
        let daemon: ServedCatalog
        let holding: FakeHolding
        let peer: CatalogPeer
        let sessions: [String]
        let folders: [String]
        let tracking = LostSessionsCatalog.ResumingTracking()

        var keeper: CatalogKeeper {
            daemon.catalog.keeper
        }

        /// The lines the shells started since the setup were handed.
        func typed() -> [String?] {
            holding.shells.dropFirst(sessions.count).map(\.input)
        }

        func keep(_ arguments: [String], for index: Int) {
            keeper.reports.programs[sessions[index]] = arguments
        }

        /// Writes a Claude Code session into a session of the catalog.
        func setClaude(for index: Int) {
            var changed = daemon.kept

            if let event = changed.set(claude: CatalogClaude(id: CatalogProgramRestartTests.claude), session: sessions[index]) {
                _ = keeper.commit(changed, events: [event])
            }
        }

        /// Ends sessions as lost, as a look that finds no holder does.
        func lose(_ indices: [Int]) {
            var changed = daemon.kept
            let events = indices.compactMap { changed.end(session: sessions[$0], because: .lost) }

            _ = keeper.commit(changed, events: events)
        }

        /// Starts the lost sessions again as the agent does at its start, and waits
        /// until it is done.
        func startLostAgain() async {
            keeper.restartLost(sessions)

            await waitUntil { keeper.isDoneRestarting }
        }
    }

    /// What the test says is in front of a session, and what the system says its
    /// process was started with.
    @MainActor
    private final class Front {
        var facts: CatalogFacts?
        var arguments: [Int32: [String]] = [:]
    }

    private func served(_ count: Int = 2, listing programs: [String] = ["lazygit", "wrapper.sh"], missingFolder: Int? = nil, log: SessionLog = .none) async throws -> Served {
        let daemon = try ServedCatalog(log: log)
        let peer = try await daemon.peer()
        let sessions = (0..<count).map { _ in UUID().uuidString }
        let folders = sessions.indices.map { daemon.folder.url.path + "/\($0)" }

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))

        for (index, session) in sessions.enumerated() {
            if index != missingFolder {
                try FileManager.default.createDirectory(atPath: folders[index], withIntermediateDirectories: true)
            }

            _ = await peer.ask(.create(id: 2 + index, session: session, in: Self.workspace, directory: folders[index]))
        }

        _ = await peer.ask(.settings(id: 20, CatalogSettings(restorePrograms: programs)))

        let served = Served(daemon: daemon, holding: try #require(daemon.fakeHolding), peer: peer, sessions: sessions, folders: folders)

        served.keeper.reports.tracking = served.tracking
        served.keeper.lostRestarts.pause = { _ in }

        return served
    }

    /// At the agent's start, a lost session that ran a listed program is typed the
    /// line that starts it again, in its folder; one that ran none is typed nothing.
    /// The longer pause follows a session that was typed a line.
    @Test func aLostSessionIsTypedItsProgramAtAStart() async throws {
        let served = try await served(3)
        var pauses: [Duration] = []

        served.keeper.lostRestarts.pause = { pauses.append($0) }
        served.keep(["lazygit", "--debug"], for: 0)
        served.keep(["lazygit"], for: 2)
        served.lose([0, 1, 2])

        await served.startLostAgain()

        #expect(served.typed() == ["command lazygit --debug", nil, "lazygit"])
        #expect(served.holding.shells.suffix(3).map(\.directory) == served.folders)
        #expect(pauses == [LostRestarts.resumeSpacing, LostRestarts.spacing])

        // The program is still kept: the start forgets nothing, and what the looks
        // then find is in `aProgramThatCameBackIsStillKept`.
        #expect(served.keeper.reports.programs[served.sessions[0]] == ["lazygit", "--debug"])

        await served.daemon.end()
    }

    /// The whole way back. A session that is started again is typed its program's
    /// line. A look finds its new shell at the prompt, which starts the wait; the
    /// next finds the shell's child a moment before it runs the program, with the
    /// shell's own arguments still, which is not the program yet; and then the
    /// program is in front, before the wait is over, which gives it up. The program
    /// is still kept.
    @Test func aProgramThatCameBackIsStillKept() async throws {
        let served = try await served(1)
        let session = served.sessions[0]
        let front = Front()

        served.keeper.reports.programPause = .milliseconds(200)
        served.keeper.reports.lookAtHolder = { _ in front.facts }
        served.keeper.reports.argumentsOf = { front.arguments[$0] }
        served.keep(["lazygit", "--debug"], for: 0)
        served.lose([0])

        #expect(await served.peer.ask(.restart(id: 30, session: session))?.status == SessionExitStatus.done)
        #expect(served.typed() == ["command lazygit --debug"])

        let socket = try #require(served.daemon.kept.session(session)?.socket)

        served.holding.running[socket] = HolderProcess(pid: 4321, socket: socket, started: 1, executable: "/t/Zutto Agent")

        // The new shell at its prompt, before the line is typed.
        front.facts = CatalogFacts(directory: served.folders[0], executable: "/bin/zsh", pid: 400, atPrompt: true)
        front.arguments = [400: ["-zsh"], 401: ["-zsh"]]
        served.keeper.lookAtSessions()

        #expect(served.keeper.reports.programLeaving[session] != nil)

        // The line is typed: the shell's child, before it runs the program.
        front.facts = CatalogFacts(directory: served.folders[0], executable: "/bin/zsh", pid: 401, atPrompt: false)
        served.keeper.lookAtSessions()

        #expect(served.keeper.reports.programLeaving[session] != nil)

        // The program, in the same process.
        front.facts = CatalogFacts(directory: served.folders[0], executable: "/opt/homebrew/bin/lazygit", pid: 401, atPrompt: false)
        front.arguments[401] = ["lazygit", "--debug"]
        served.keeper.lookAtSessions()

        #expect(served.keeper.reports.programLeaving.isEmpty)

        try await Task.sleep(for: served.keeper.reports.programPause * 3)

        #expect(served.keeper.reports.programs[session] == ["lazygit", "--debug"])

        await served.daemon.end()
    }

    /// Start Again, a `restart` of a session that ended, types the program's line.
    @Test func startAgainTypesTheProgram() async throws {
        let served = try await served()

        served.keep(["lazygit", "--path", "my repo"], for: 0)
        served.lose([0, 1])

        #expect(await served.peer.ask(.restart(id: 30, session: served.sessions[0]))?.status == SessionExitStatus.done)
        #expect(await served.peer.ask(.restart(id: 31, session: served.sessions[1]))?.status == SessionExitStatus.done)

        #expect(served.typed() == ["command lazygit --path 'my repo'", nil])

        await served.daemon.end()
    }

    /// A session from before an update, started again under the agent's own
    /// program, is typed the line of the program that ran in its old shell.
    @Test func aSessionFromBeforeAnUpdateIsTypedItsProgram() async throws {
        let served = try await served()

        for session in served.sessions {
            let socket = try #require(served.daemon.kept.session(session)?.socket)

            served.holding.running[socket] = HolderProcess(pid: 4000, socket: socket, started: 1, executable: "/old/Zutto Agent")
            served.holding.outdated.insert(socket)
        }

        served.keep(["lazygit", "--debug"], for: 0)

        #expect(await served.peer.ask(.restartOutdated(id: 30))?.status == SessionExitStatus.done)

        await waitUntil(timeout: .seconds(30)) { !served.keeper.isRenewing }

        #expect(served.typed() == ["command lazygit --debug", nil])
        #expect(served.sessions.map { served.daemon.kept.session($0)?.state } == [.running, .running])

        await served.daemon.end()
    }

    /// A session that has a Claude Code session is typed the line that resumes it,
    /// also when a listed program is kept for it.
    @Test func claudeCodesLineWins() async throws {
        let served = try await served()

        served.setClaude(for: 0)
        served.setClaude(for: 1)
        served.keep(["lazygit"], for: 0)
        served.keep(["lazygit"], for: 1)
        served.lose([0, 1])

        #expect(await served.peer.ask(.restart(id: 30, session: served.sessions[0]))?.status == SessionExitStatus.done)

        await served.startLostAgain()

        #expect(served.typed() == ["resume " + Self.claude, "resume " + Self.claude])

        await served.daemon.end()
    }

    /// The setting for Claude Code is about Claude Code alone: with it off, a listed
    /// program still comes back, in a session with a Claude Code session too, and
    /// Claude Code's line is not asked for.
    @Test func programsComeBackWithClaudeCodeSwitchedOff() async throws {
        let served = try await served(3)

        _ = await served.peer.ask(.settings(id: 21, CatalogSettings(resumeClaude: false)))

        served.setClaude(for: 0)
        served.setClaude(for: 2)
        served.keep(["lazygit"], for: 0)
        served.keep(["lazygit", "--debug"], for: 1)
        served.lose([0, 1, 2])

        #expect(await served.peer.ask(.restart(id: 30, session: served.sessions[0]))?.status == SessionExitStatus.done)

        await served.startLostAgain()

        #expect(served.typed() == ["lazygit", "command lazygit --debug", nil])
        #expect(!served.tracking.asked)

        await served.daemon.end()
    }

    /// A `restart` that says not to resume types nothing, a listed program neither.
    @Test func restartThatSaysNotToResumeTypesNothing() async throws {
        let served = try await served()

        served.keep(["lazygit"], for: 0)
        served.lose([0])

        #expect(await served.peer.ask(.restart(id: 30, session: served.sessions[0], resume: false))?.status == SessionExitStatus.done)

        #expect(served.typed() == [nil])

        await served.daemon.end()
    }

    /// In a folder that is gone the new shell starts at home, where the program was
    /// not started: nothing is typed, at the agent's start and at Start Again.
    @Test func nothingIsTypedInAFolderThatIsGone() async throws {
        let served = try await served(missingFolder: 0)

        served.keep(["lazygit"], for: 0)
        served.keep(["lazygit"], for: 1)
        served.lose([0, 1])

        #expect(await served.peer.ask(.restart(id: 30, session: served.sessions[0]))?.status == SessionExitStatus.done)

        served.lose([0])

        await served.startLostAgain()

        #expect(served.typed() == [nil, nil, "lazygit"])

        await served.daemon.end()
    }

    /// The list is asked when the line is made: a program taken off it since it was
    /// kept does not come back.
    @Test func aProgramTakenOffTheListIsNotTyped() async throws {
        let served = try await served()

        served.keep(["lazygit"], for: 0)
        served.lose([0])

        _ = await served.peer.ask(.settings(id: 21, CatalogSettings(restorePrograms: ["btop"])))

        #expect(await served.peer.ask(.restart(id: 30, session: served.sessions[0]))?.status == SessionExitStatus.done)

        #expect(served.typed() == [nil])

        await served.daemon.end()
    }

    /// A script that an interpreter ran is typed by itself while it can be run from
    /// where the new shell starts, the session's folder, and with its interpreter
    /// once it cannot: its right to run taken away, or a folder in its place.
    @Test func aScriptIsTypedByItselfWhileItCanBeRunFromTheSessionsFolder() async throws {
        let served = try await served(1)
        let script = served.folders[0] + "/wrapper.sh"

        served.keep(["/bin/bash", "./wrapper.sh", "two words"], for: 0)
        served.lose([0])

        #expect(served.keeper.programLine(for: try #require(served.daemon.kept.session(served.sessions[0]))) == "command /bin/bash ./wrapper.sh 'two words'")

        try Data("#!/bin/bash\n".utf8).write(to: URL(fileURLWithPath: script))

        #expect(served.keeper.programLine(for: try #require(served.daemon.kept.session(served.sessions[0]))) == "command /bin/bash ./wrapper.sh 'two words'")

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script)

        #expect(served.keeper.programLine(for: try #require(served.daemon.kept.session(served.sessions[0]))) == "command ./wrapper.sh 'two words'")

        // Said with its whole path, it is looked for there.
        served.keep(["/bin/bash", script], for: 0)

        #expect(await served.peer.ask(.restart(id: 30, session: served.sessions[0]))?.status == SessionExitStatus.done)
        #expect(served.typed() == [script])

        try FileManager.default.removeItem(atPath: script)
        try FileManager.default.createDirectory(atPath: script, withIntermediateDirectories: true)

        #expect(served.keeper.programLine(for: try #require(served.daemon.kept.session(served.sessions[0]))) == "command /bin/bash \(script)")

        await served.daemon.end()
    }

    /// A file with the right to be run and no `#!` line is one the person handed an
    /// interpreter themselves, as in `python3 ./tui.py`, where a Mac says python with
    /// its whole path: the interpreter stays, as a shell would hand the file to `sh`.
    @Test func aFileWithoutAFirstLineThatChoosesItsInterpreterKeepsTheInterpreter() async throws {
        let served = try await served(1, listing: ["tui.py"])
        let script = served.folders[0] + "/tui.py"
        let python = "/opt/Python.app/Contents/MacOS/Python"

        served.keep([python, "./tui.py", "x"], for: 0)
        served.lose([0])

        let session = try #require(served.daemon.kept.session(served.sessions[0]))

        for text in ["print('no first line')\n", "#", ""] {
            try Data(text.utf8).write(to: URL(fileURLWithPath: script))
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script)

            #expect(served.keeper.programLine(for: session) == "command \(python) ./tui.py x", "\(text)")
        }

        try Data("#!/usr/bin/env python3\nprint('a first line')\n".utf8).write(to: URL(fileURLWithPath: script))

        #expect(served.keeper.programLine(for: session) == "command ./tui.py x")

        await served.daemon.end()
    }

    /// What is no regular file is never opened to look for its first line: a named
    /// pipe with the right to be run would hold whoever opens it until somebody
    /// writes to it. The interpreter stays, and the answer comes at once.
    @Test func aNamedPipeInPlaceOfTheScriptIsNotOpened() async throws {
        let served = try await served(1)
        let script = served.folders[0] + "/wrapper.sh"

        served.keep(["/bin/bash", "./wrapper.sh"], for: 0)
        served.lose([0])

        #expect(mkfifo(script, 0o700) == 0)

        let session = try #require(served.daemon.kept.session(served.sessions[0]))

        #expect(served.keeper.programLine(for: session) == "command /bin/bash ./wrapper.sh")

        // A link to a script is the script.
        try FileManager.default.removeItem(atPath: script)
        try Data("#!/bin/bash\n".utf8).write(to: URL(fileURLWithPath: served.folders[0] + "/real.sh"))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: served.folders[0] + "/real.sh")
        try FileManager.default.createSymbolicLink(atPath: script, withDestinationPath: "real.sh")

        #expect(served.keeper.programLine(for: session) == "./wrapper.sh")

        await served.daemon.end()
    }

    /// The sessions of a workspace that closes lose their programs together, and the
    /// file is written once for them all: with a folder where it is written first,
    /// one try is said in the log, not one for each session.
    @Test func aWorkspaceThatClosesHasTheProgramsWrittenOnce() async throws {
        let lines = LogLines()
        let served = try await served(3, log: lines.log)
        let file = served.daemon.place.programs

        for index in 0..<3 {
            served.keep(["lazygit", "--debug"], for: index)
        }

        served.keeper.writePrograms()

        #expect(try String(contentsOfFile: file, encoding: .utf8).contains(served.sessions[2]))

        try FileManager.default.createDirectory(atPath: file + ".new", withIntermediateDirectories: false)

        #expect(await served.peer.ask(.close(id: 40, workspace: Self.workspace))?.status == SessionExitStatus.done)
        #expect(served.keeper.reports.programs.isEmpty)
        #expect(lines.errors.filter { $0.contains("were not kept") }.count == 1)

        // And written, with nothing in the way.
        try FileManager.default.removeItem(atPath: file + ".new")
        served.keeper.writePrograms()

        #expect(try String(contentsOfFile: file, encoding: .utf8) == "{}")

        await served.daemon.end()
    }
}
