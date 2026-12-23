//
//  ToolAgentTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// `zutto-session` as the agent of a Linux machine: `connect` starts the daemon in its
/// own places when nobody keeps the catalog, and reaches it; the daemon outlives it, a
/// second `connect` starts none, and one that is gone is started again, adopting its
/// holders, also one started from a file an update replaced since. Each test's agent
/// is of a kind of its own, in a home folder of its own, so that tests that run side
/// by side share nothing, and nothing of the person's.
@Suite(.enabled(if: Platform.toolIsTheAgent))
@MainActor
struct ToolAgentTests {
    @Test func connectStartsTheAgentWhichOutlivesIt() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox)
            let run = try agent.connect()

            run.transport.send(LinkRun.hello)

            let hello = try #require(await agent.reply(on: run, to: nil))
            let pid = try #require(hello.pid)

            agent.note(pid)

            #expect(hello.agent == CompiledNumber.agent)
            #expect(hello.agentVersion == CompiledNumber.version)
            #expect((hello.installed ?? 0) > 0)
            #expect(hello.build == "\(hello.agent ?? 0)-\(hello.installed ?? 0)")

            run.transport.close()

            #expect(await run.ended() == .exited(EXIT_SUCCESS))
            #expect(sandbox.isAlive(pid))

            // Under the machine's id.
            let machine = LinuxAgentPlaces.machine(id: Platform.machineID, hostName: Platform.hostName)

            #expect(agent.places.catalogFolder == agent.home.url.path + "/.local/share/zutto-\(agent.kind)/catalog/\(machine)")
            #expect(FileManager.default.fileExists(atPath: agent.places.catalog.file))
            #expect(SocketByHand.isSocket(at: agent.places.agentSocket))
        }
    }

    /// The daemon `connect` starts is cut loose from it, and from the folder it was
    /// started in: a session of its own, the null device on its standard three, and
    /// the root folder.
    @Test func daemonIsDetached() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox)
            let pid = try #require(await agent.helloThroughConnect())

            #expect(getsid(pid) == pid)

            for descriptor in 0...2 {
                #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: "/proc/\(pid)/fd/\(descriptor)")) == "/dev/null")
            }

            #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: "/proc/\(pid)/cwd")) == "/")
        }
    }

    /// A daemon that cannot keep its catalog ends before it listens, and says why:
    /// `connect` ends with 69 and the reason, and nothing is left behind that would
    /// keep the next daemon from listening, once the catalog can be kept.
    @Test(.enabled(if: getuid() != 0, "root writes into a folder it may not"))
    func agentThatCannotKeepItsCatalogEndsAndTheNextConnectStartsOne() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox)
            let share = agent.home.url.path + "/.local/share"

            try FileManager.default.createDirectory(atPath: share, withIntermediateDirectories: true)
            chmod(share, 0o555)

            defer {
                chmod(share, 0o755)
            }

            let run = try agent.connect()
            let end = await run.ended()
            let said = await run.child.complaints.value

            run.transport.close()

            #expect(end == .exited(AgentBridge.noAgent))
            #expect(said.contains(agent.places.catalogFolder))
            #expect(said.contains(String(cString: strerror(EACCES))))
            #expect(!AgentBridge.isHeld(agent.places.lock))
            await waitUntil { agent.processes().isEmpty }
            #expect(agent.processes().isEmpty)

            chmod(share, 0o755)

            let pid = try #require(await agent.helloThroughConnect())

            #expect(sandbox.isAlive(pid))
        }
    }

    @Test func secondConnectStartsNone() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox)
            let first = try #require(await agent.helloThroughConnect())
            let second = try #require(await agent.helloThroughConnect())

            #expect(first == second)
        }
    }

    /// Two at once start two daemons: one keeps the catalog, and both reach it. The
    /// other ends while its `connect` runs, which keeps nothing of it.
    @Test func twoConnectsAtOnceReachOneAgent() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox)
            let runs = [try agent.connect(), try agent.connect()]

            for run in runs {
                run.transport.send(LinkRun.hello)
            }

            var pids: [Int32] = []

            for run in runs {
                let pid = try #require(await agent.reply(on: run, to: nil)?.pid)

                agent.note(pid)
                pids.append(pid)
            }

            #expect(Set(pids).count == 1)

            // What is left of the connects' children is the agent alone.
            let children = {
                runs.flatMap { run in ToolAgentPlace.children(of: run.child.pid) }.filter { !pids.contains($0) }
            }

            await waitUntil(timeout: .seconds(10)) { children().isEmpty }
            #expect(children().isEmpty)

            for run in runs {
                run.transport.close()
                #expect(await run.ended() == .exited(EXIT_SUCCESS))
            }
        }
    }

    /// Nothing but a connection starts it again: the next one does, and the new agent
    /// adopts the holder the killed one started.
    @Test func killedAgentIsStartedAgainByTheNextConnectAndAdoptsItsHolders() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox)
            let run = try agent.connect()

            run.transport.send(LinkRun.hello)

            let first = try #require(await agent.reply(on: run, to: nil)?.pid)
            let workspace = UUID().uuidString
            let session = UUID().uuidString

            agent.note(first)
            run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 2, CatalogWorkspace(id: workspace, number: 1))))
            #expect(await agent.reply(on: run, to: 2)?.status == SessionExitStatus.done)
            run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 3, session: session, in: workspace)))
            #expect(await agent.reply(on: run, to: 3)?.status == SessionExitStatus.done)

            let holder = try #require(agent.holders().first)

            agent.note(holder.pid)
            SystemByHand.kill(first, SIGKILL)
            await waitUntil { !sandbox.isAlive(first) }
            run.transport.close()
            _ = await run.ended()

            let again = try agent.connect()

            again.transport.send(LinkRun.hello)

            let second = try #require(await agent.reply(on: again, to: nil)?.pid)

            agent.note(second)
            again.transport.send(DaemonLine.encoded(CatalogRequest.list(id: 2)))

            let listed = await agent.reply(on: again, to: 2)

            #expect(second != first)
            #expect(listed?.sessions?.first { $0.id == session }?.state == .running)
            #expect(agent.holders() == [holder])

            again.transport.close()
            _ = await again.ended()
        }
    }

    /// An update puts a new file in the program's place while the agent runs (`install`
    /// over it). A holder the agent starts after that runs the file that is gone, which
    /// the system says as `<path> (deleted)`: it is listed at the program's path all
    /// the same, and is the agent's own, which the next agent, from the new file,
    /// adopts once the one that started it is gone.
    @Test func holderStartedAfterTheProgramWasReplacedIsTheAgentsOwn() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox, fromACopy: true)
            let run = try agent.connect()

            run.transport.send(LinkRun.hello)

            let first = try #require(await agent.reply(on: run, to: nil)?.pid)
            let workspace = UUID().uuidString
            let session = UUID().uuidString

            agent.note(first)

            // `install` writes a new file and renames it over the old, or removes the
            // old first: either way the agent runs a file that is gone.
            let install = try ProgramByHand("/bin/sh", arguments: ["-c", #"install -m 755 "$0" "$1""#, sandbox.tool, agent.tool])

            await waitUntil(timeout: .seconds(20)) { !install.isRunning }
            #expect(install.terminationStatus == EXIT_SUCCESS)
            #expect(SystemByHand.executablePath(of: first) == agent.tool + " (deleted)")

            run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 2, CatalogWorkspace(id: workspace, number: 1))))
            #expect(await agent.reply(on: run, to: 2)?.status == SessionExitStatus.done)
            run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 3, session: session, in: workspace)))
            #expect(await agent.reply(on: run, to: 3)?.status == SessionExitStatus.done)

            let holder = try #require(agent.holders().first)

            agent.note(holder.pid)
            #expect(SystemByHand.executablePath(of: holder.pid) == agent.tool + " (deleted)")
            #expect(holder.executable == agent.tool)
            #expect(AgentSystem.tool.kinship(agent.tool).isOwn(holder))

            SystemByHand.kill(first, SIGKILL)
            await waitUntil { !sandbox.isAlive(first) }
            run.transport.close()
            _ = await run.ended()

            let again = try agent.connect()

            again.transport.send(LinkRun.hello)

            let second = try #require(await agent.reply(on: again, to: nil)?.pid)

            agent.note(second)
            #expect(SystemByHand.executablePath(of: second) == agent.tool)
            again.transport.send(DaemonLine.encoded(CatalogRequest.list(id: 2)))

            let listed = await agent.reply(on: again, to: 2)

            #expect(listed?.sessions?.first { $0.id == session }?.state == .running)
            #expect(agent.holders() == [holder])

            again.transport.close()
            _ = await again.ended()
        }
    }

    /// A daemon started while another keeps the catalog says so to whoever started
    /// it, and leaves with 0.
    @Test func daemonWhileAnotherKeepsTheCatalogSaysKeptAndLeaves() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox)

            _ = try #require(await agent.helloThroughConnect())

            let (reading, writing) = DescriptorPipes.pipe()
            let daemon = try ProgramByHand(
                sandbox.tool,
                arguments: [DaemonProgram.daemonWord, DaemonProgram.readyOption, "1"],
                environment: agent.environment,
                output: writing
            )

            close(writing)
            sandbox.note(session: daemon.processIdentifier)

            guard case .line(let line) = await SessionStarter.firstLine(from: reading, within: .seconds(20)) else {
                Issue.record("the daemon said nothing")

                return
            }

            #expect(AgentReadiness(line: line) == .kept)

            await waitUntil(timeout: .seconds(20)) { !daemon.isRunning }

            #expect(daemon.terminationStatus == EXIT_SUCCESS)
        }
    }

    @Test(arguments: [DaemonProgram.connectWord, DaemonProgram.daemonWord])
    func kindThatIsNoNameIsUsage(word: String) async throws {
        try await SessionSandbox.run { sandbox in
            let run = try await sandbox.runTool([word], environment: [AgentKind.variable: "Not/a/kind"])

            #expect(run.status == EX_USAGE)
            #expect(String(decoding: run.errors, as: UTF8.self).contains(AgentKind.variable))
        }
    }

    /// `connect` to a socket that was named calls the agent what the program calls
    /// it on Linux, where the agent is the program itself.
    @Test func connectToANamedSocketCallsTheAgentItsAgent() async throws {
        try await SessionSandbox.run { sandbox in
            let folder = try TemporaryFolder.short()
            let run = try await sandbox.runTool([
                DaemonProgram.connectWord,
                DaemonProgram.socketOption, folder.url.path + "/agent",
                DaemonProgram.catalogOption, folder.url.path + "/catalog",
            ])
            let said = String(decoding: run.errors, as: UTF8.self)

            #expect(run.status == AgentBridge.noAgent)
            #expect(said.contains("\(AgentBridge.itsAgent) is not running"))
            #expect(!said.contains(AgentBridge.zuttoAgent))
        }
    }

    @Test func versionSaysTheVersionAndTheNumber() async throws {
        try await SessionSandbox.run { sandbox in
            let run = try await sandbox.runTool([DaemonProgram.versionWord])
            let version = try #require(CompiledNumber.version)
            let number = try #require(CompiledNumber.agent)

            #expect(run.status == EXIT_SUCCESS)
            #expect(String(decoding: run.output, as: UTF8.self) == "zutto-session \(version), build \(number)\n")
        }
    }
}

/// The places of a test's agent of a kind of its own, in a home folder of its own,
/// and what ends it and removes them afterwards.
@MainActor
final class ToolAgentPlace {
    let home: TemporaryFolder
    let kind: String
    let places: LinuxAgentPlaces
    let tool: String

    /// What a holder starts in place of the account's shell: a script that becomes
    /// `cat`, as a program a login shell's name would not do for (BusyBox's).
    private let shell: String

    /// The agent's processes to end afterwards.
    private var pids: Set<pid_t> = []

    /// - Parameter fromACopy: Whether the agent runs from a copy of the program in
    ///   its home folder, which a test may replace, and not from the tests' own.
    init(_ sandbox: SessionSandbox, fromACopy: Bool = false) throws {
        home = try TemporaryFolder()
        kind = "t" + UUID().uuidString.lowercased().filter(\.isHexDigit).prefix(12)
        tool = fromACopy ? home.url.path + "/" + SessionProgram.toolName : sandbox.tool
        shell = home.url.path + "/shell"
        places = LinuxAgentPlaces(
            home: home.url.path,
            uid: getuid(),
            machine: LinuxAgentPlaces.machine(id: Platform.machineID, hostName: Platform.hostName),
            kind: try #require(AgentKind(name: kind))
        )

        try "#!/bin/sh\nexec /bin/cat\n".write(toFile: shell, atomically: true, encoding: .utf8)
        chmod(shell, 0o755)

        if fromACopy {
            try FileManager.default.copyItem(atPath: sandbox.tool, toPath: tool)
            chmod(tool, 0o755)
        }

        // Every process of the agent's kind, also a daemon a test that failed early
        // never noted.
        sandbox.afterwards.append { [self] in
            for pid in pids.union(holders().map(\.pid)).union(processes()) {
                SystemByHand.kill(pid, SIGKILL)
            }

            try? FileManager.default.removeItem(atPath: places.socketFolder)
        }
    }

    /// What the program is started with.
    var environment: [String: String] {
        ["HOME": home.url.path, AgentKind.variable: kind, "SHELL": shell]
    }

    /// `connect` of the agent's program, or of another file of it, with pipes on its
    /// standard input and output.
    func connect(through program: String? = nil) throws -> LinkRun {
        try LinkRun(program ?? tool, [DaemonProgram.connectWord], environment: environment)
    }

    /// The reply to a request of this id, or to `hello` for none, once it came.
    func reply(on run: LinkRun, to id: Int?) async -> CatalogReply? {
        func found() -> CatalogReply? {
            run.lines.lazy
                .compactMap { DaemonLine.decoded(CatalogReply.self, from: $0) }
                .first { id == nil ? $0.daemon != nil : $0.id == id }
        }

        await waitUntil(timeout: .seconds(30)) { found() != nil || run.hasEnded }

        return found()
    }

    /// The agent's process, as `hello` through a `connect` that ends at once says it.
    func helloThroughConnect() async -> pid_t? {
        guard let run = try? connect() else {
            return nil
        }

        run.transport.send(LinkRun.hello)

        let pid = await reply(on: run, to: nil)?.pid

        run.transport.close()
        _ = await run.ended()
        pid.map(note)

        return pid
    }

    /// Ends a process of the agent's afterwards.
    func note(_ pid: pid_t) {
        pids.insert(pid)
    }

    /// The processes that were started with the agent's kind and still run: its
    /// daemons and holders, and a `connect` that runs. The system says it on Linux
    /// alone, where the agent is.
    func processes() -> [pid_t] {
        let entry = Array("\(AgentKind.variable)=\(kind)".utf8)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/proc")) ?? []

        return names.compactMap { pid_t($0) }.filter { pid in
            guard pid != getpid(), let environment = FileManager.default.contents(atPath: "/proc/\(pid)/environ") else {
                return false
            }

            return environment.split(separator: 0).contains { Array($0) == entry }
        }
    }

    /// The children of a process, also those that ended and were not asked about.
    static func children(of parent: pid_t) -> [pid_t] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/proc")) ?? []

        return names.compactMap { pid_t($0) }.filter { SystemByHand.parent(of: $0) == parent }
    }

    /// The holders in the agent's folder.
    func holders() -> [HolderProcess] {
        ProgramProcesses.holders(inside: places.socketFolder) ?? []
    }
}
