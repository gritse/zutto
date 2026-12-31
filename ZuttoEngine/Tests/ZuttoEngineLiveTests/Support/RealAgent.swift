//
//  RealAgent.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// A store of a test's own and one machine in it: an `sshd` of the test's own on
/// 127.0.0.1, and Zutto's agent started by the test from the program it was handed,
/// on a socket and with a catalog of its own in a folder of the test's own
/// (`zutto-session daemon --socket … --catalog …`). In the server's home folder is a
/// `zutto-session` as a person installs one on a Linux machine, a script that hands
/// the agent's words on to that agent: so the engine reaches it with the very line it
/// runs on a Linux machine, and nothing of a person's Zutto is anywhere near.
///
/// Whoever made this ends the agent (`end`), by its process and those it started.
/// The agent runs under a script that is told what to do through a pipe, and that
/// ends the agent, what it started and the folder when the pipe ends: so nothing is
/// left behind either when the test's process dies.
@MainActor
final class RealAgent {
    /// The program to test with, as the environment names it, or `nil` without one.
    nonisolated static let program = ProcessInfo.processInfo.environment["ZUTTO_ENGINE_AGENT"]
        .flatMap { $0.isEmpty ? nil : URL(filePath: $0) }

    /// The build number the agent is told to say it has.
    nonisolated static let number = 13

    let sshd: TestSSHD
    let store: ZuttoStore
    let background = FakeBackgroundTime()
    let network = FakeNetworkWatch()

    /// The phone's notifications: the person allows them.
    let notifications = FakeNotifications()

    /// The folder of the agent's sockets and its catalog: short, as a socket's path
    /// holds 103 bytes and a session's is named by a UUID.
    let folder = URL(filePath: "/tmp/zutto-e-\(UUID().uuidString.prefix(8).lowercased())", directoryHint: .isDirectory)

    /// The script the agent runs under, and the pipe it is told through, once an
    /// agent was started.
    private var watcher: Process?
    private var telling: FileHandle?

    /// Whether the script was told to run an agent, and not to end it since.
    private var runsAgent = false

    /// The machine, once it was added.
    private(set) var added: Machine?

    var machine: Machine {
        guard let added else {
            fatalError("the machine was not added yet")
        }

        return added
    }

    /// What a session of the agent runs in place of the account's shell, as a
    /// script, or `nil` for the program that only reports and stays.
    private let sessionScript: String?

    /// Starts the server and the agent, and installs the agent's program in the
    /// server's home folder.
    ///
    /// - Parameters:
    ///   - sessionScript: What a session runs, as a script: for a test that types
    ///     into a real shell.
    ///   - tabTimes: How long the open tab waits.
    ///   - messages: Where the agent hands over what it has for the phone, or `nil` for the
    ///     engine's own place.
    init(sessions sessionScript: String? = nil, tabTimes: TabTimes = TabTimes(), messages: URL? = nil) async throws {
        self.sessionScript = sessionScript
        sshd = try TestSSHD()

        var services = EngineServices.real(
            keeping: sshd.kept,
            limits: SSHLimits(connecting: .seconds(5), login: .seconds(5)),
            background: background,
            network: network
        )

        services.tabTimes = tabTimes
        services.pushMessages = messages ?? services.pushMessages
        services.notifications = notifications
        services.pushTokens = notifications
        store = ZuttoStore(services: services)

        notifications.onToken = { [weak store] in
            store?.took(notificationToken: $0)
        }

        // After every action the state and what carries it out say the same.
        store.afterSend = { [weak store] in
            for disagreement in store?.disagreements ?? [] {
                Issue.record("the state and what carries it out disagree: \(disagreement)")
            }
        }

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        try installAgent()
        try await startAgent()

        store.becameActive()
        await store.whenTheKeychainIsQuiet()
    }

    /// An agent that a test did not get to end, as it failed before, is ended all
    /// the same, with what it started, and its folder goes.
    isolated deinit {
        endNow()
    }

    private var socket: String {
        folder.appending(path: "agent").path
    }

    private var catalog: String {
        folder.appending(path: "catalog").path
    }

    /// What a session of the agent runs in place of the account's shell: a program
    /// that names its terminal, reports that it needs the person, as a program in a
    /// tab does (OSC 7501), and runs a program that stays, with job control, so that
    /// the program has the terminal's foreground as one started at a prompt has it.
    private var shell: URL {
        folder.appending(path: "shell.sh")
    }

    /// Installs `zutto-session` in the server's home folder: the agent's words, as
    /// the engine runs them on a Linux machine, handed on to the agent of this test.
    func installAgent() throws {
        guard let program = Self.program else {
            return
        }

        try sshd.install(agentScript: """
            #!/bin/sh
            case "$1" in
            connect) exec "\(program.path)" connect --socket "\(socket)" --catalog "\(catalog)" ;;
            *) exec "\(program.path)" "$@" ;;
            esac

            """)
    }

    /// The script the agent runs under: `watch.sh <folder> <the agent's command>`.
    /// It starts the agent and writes its process into the folder; then it does what
    /// its standard input says, a word a line: `stop` ends the agent and every
    /// process it started, `start` starts it again. When its input ends, as when the
    /// test's process is gone, it ends them too and removes the folder.
    private static let watching = """
        #!/bin/sh
        set -u
        trap '' HUP INT

        folder=$1
        shift
        agent=

        # Every process below one, each named before what it started.
        descendants() {
            for child in $(pgrep -P "$1"); do
                echo "$child"
                descendants "$child"
            done
        }

        stop() {
            [ -n "$agent" ] || return 0

            started=$(descendants $agent)
            kill $agent 2> /dev/null
            ( sleep 5; kill -9 $agent 2> /dev/null ) &
            late=$!
            wait $agent 2> /dev/null
            kill $late 2> /dev/null
            kill $started 2> /dev/null
            sleep 0.2
            kill -9 $started 2> /dev/null
            agent=
            rm -f "$folder/agent.pid"
        }

        start() {
            stop
            "$@" < /dev/null > /dev/null 2>&1 &
            agent=$!
            echo $agent > "$folder/agent.pid"
        }

        start "$@"

        while read -r word; do
            case "$word" in
            stop) stop ;;
            start) start "$@" ;;
            esac
        done

        stop
        rm -rf "$folder"

        """

    /// Where the script says which process the agent is, while one runs.
    private var agentProcessFile: String {
        folder.appending(path: "agent.pid").path
    }

    /// Starts the agent, and waits until it listens.
    func startAgent() async throws {
        guard let program = Self.program, !runsAgent else {
            return
        }

        try (sessionScript ?? """
            #!/bin/sh
            printf '\\033]2;building\\007'
            printf '\\033]7501;state=blocked:app=claude-code\\007'
            set -m
            sleep 86400

            """).write(to: shell, atomically: false, encoding: .utf8)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shell.path)

        if let telling {
            try telling.write(contentsOf: Data("start\n".utf8))
        } else {
            let script = folder.appending(path: "watch.sh")
            let process = Process()
            let pipe = Pipe()

            try Self.watching.write(to: script, atomically: false, encoding: .utf8)

            process.executableURL = URL(filePath: "/bin/sh")
            process.arguments = [
                script.path, folder.path, program.path,
                "daemon", "--socket", folder.appending(path: "daemon-test").path, "--catalog", catalog, "--agent", "\(Self.number)",
                "--holder-shell", shell.path,
            ]
            process.standardInput = pipe
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice

            try process.run()
            watcher = process
            telling = pipe.fileHandleForWriting
        }

        runsAgent = true

        let listens = await eventually(within: .seconds(20)) {
            FileManager.default.fileExists(atPath: agentProcessFile) && FileManager.default.fileExists(atPath: socket)
        }

        guard listens else {
            throw TestSSHD.Failure(what: "the agent does not listen on \(socket)")
        }
    }

    /// Ends the agent and what it started, by their processes, and waits until the
    /// agent is gone. Its catalog stays for the next one.
    func stopAgent() async {
        guard runsAgent, let telling else {
            return
        }

        runsAgent = false
        try? telling.write(contentsOf: Data("stop\n".utf8))
        _ = await eventually(within: .seconds(15)) { !FileManager.default.fileExists(atPath: agentProcessFile) }
    }

    /// Ends the agent and removes its folder, and waits until both are gone.
    func end() async {
        endNow()

        if let watcher {
            _ = await eventually(within: .seconds(15)) { !watcher.isRunning }
        }

        watcher = nil
        try? FileManager.default.removeItem(at: folder)
    }

    /// Lets go of the pipe: the script ends the agent and what it started, and
    /// removes the folder.
    private func endNow() {
        runsAgent = false
        try? telling?.close()
        telling = nil

        // No script that would: no agent was ever started.
        if watcher == nil {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    /// Waits until something holds on the main actor.
    func eventually(within limit: Duration = .seconds(30), _ holds: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + limit

        while !holds() {
            if ContinuousClock.now >= end {
                return false
            }

            try? await Task.sleep(for: .milliseconds(10))
        }

        return true
    }

    /// Adds the server as a Linux machine, puts the phone's key there and trusts the
    /// host key it shows. What its agent says then is the test's to wait for.
    ///
    /// - Parameter network: What stands before the server, if anything does.
    func add(behind network: TestNetwork? = nil) async throws {
        guard case .ready(let line) = store.phoneKey else {
            throw TestSSHD.Failure(what: "the store has no key: \(store.phoneKey)")
        }

        try sshd.authorize([line])

        var draft = MachineDraft()

        draft.name = "A Linux machine"
        draft.host = "127.0.0.1"
        draft.port = String(network?.port ?? sshd.port)
        draft.user = sshd.user
        draft.system = .linux

        let id = try #require(store.addAndSave(draft))
        let machine = try #require(store.machine(id))

        added = machine

        #expect(await eventually { machine.hostKeyQuestion != nil })

        store.trust(try #require(machine.hostKeyQuestion))
    }

    /// A second phone: a store of its own, with a key and an installation's id of
    /// its own, which the server takes too and which has trusted the server's key.
    /// Its machine is connected when this returns.
    func anotherPhone() async throws -> (store: ZuttoStore, machine: Machine) {
        guard case .ready(let own) = store.phoneKey else {
            throw TestSSHD.Failure(what: "the store has no key: \(store.phoneKey)")
        }

        let kept = folder.appending(path: "another-phone", directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: kept, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])

        let other = ZuttoStore(services: .real(
            keeping: kept,
            limits: SSHLimits(connecting: .seconds(5), login: .seconds(5))
        ))

        other.becameActive()
        await other.whenTheKeychainIsQuiet()

        guard case .ready(let line) = other.phoneKey else {
            throw TestSSHD.Failure(what: "the second store has no key: \(other.phoneKey)")
        }

        try sshd.authorize([own, line])

        var draft = MachineDraft()

        draft.name = "A Linux machine"
        draft.host = "127.0.0.1"
        draft.port = String(sshd.port)
        draft.user = sshd.user
        draft.system = .linux

        let id = try #require(other.addAndSave(draft))
        let machine = try #require(other.machine(id))

        #expect(await eventually { machine.hostKeyQuestion != nil })
        other.trust(try #require(machine.hostKeyQuestion))
        #expect(await eventually { machine.standing == .connected })

        return (other, machine)
    }

    /// The processes that hold a session of this test's agent, by the session's id
    /// on their command lines.
    func holders(of session: String) -> [pid_t] {
        let process = Process()
        let pipe = Pipe()

        process.executableURL = URL(filePath: "/usr/bin/pgrep")
        process.arguments = ["-f", "serve .*\(folder.lastPathComponent).*\(session)"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        guard (try? process.run()) != nil else {
            return []
        }

        let said = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)

        process.waitUntilExit()

        return said.split(whereSeparator: \.isNewline).compactMap { pid_t($0) }
    }

    /// Adds the machine and waits until it is connected to the agent.
    func connect(behind network: TestNetwork? = nil) async throws {
        try await add(behind: network)

        #expect(await eventually { machine.standing == .connected })
    }

    /// Connects, and opens a tab with the shell of this test's sessions, which says `ready> `.
    func tab(
        behind network: TestNetwork,
        in terminals: HeadlessTerminals
    ) async throws -> (terminal: TabTerminal, other: RemoteAgentChannel) {
        try await connect(behind: network)

        let other = try await anotherZutto().channel
        let workspace = UUID().uuidString

        other.send(.create(id: 1, CatalogWorkspace(id: workspace, number: 1, name: "Work")))
        other.send(.create(id: 2, session: UUID().uuidString, in: workspace, name: "shell"))
        #expect(await eventually { machine.workspaces?.first?.tabs.count == 1 })

        let terminal = store.terminal(for: try #require(machine.workspaces?.first?.tabs.first).id)

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await eventually { terminal.takesInput && terminals.newest?.printed.contains("ready> ") == true })

        return (terminal, other)
    }

    /// The words that reach the machine's agent, as the engine runs them.
    private var words: AgentCommand {
        .connect(on: .linux, of: .tests)
    }

    /// Asks the agent that answers on the machine which process it is, on a
    /// connection of the test's own over the machine's link.
    func agentProcess() async throws -> pid_t {
        let asker = try #require(store.connections.asker(for: machine.id))

        if let failure = await asker.whenOpen() {
            throw TestSSHD.Failure(what: "no connection to ask the agent on: \(failure.message)")
        }

        let program = try await asker.run(words)
        let transport = program.transport

        defer {
            transport.close()
        }

        transport.send(DaemonLine.encoded(CatalogRequest.hello()))

        guard case .line(let line) = await DaemonLine.read(from: transport.received, within: .seconds(20)),
              let process = DaemonLine.decoded(CatalogReply.self, from: line)?.pid else {
            throw TestSSHD.Failure(what: "the agent did not say which process it is")
        }

        return process
    }

    /// Another Zutto's connection to the same agent, over the machine's link: what
    /// it asks there is told to the store as what happens on the machine.
    func anotherZutto() async throws -> (channel: RemoteAgentChannel, lines: AsyncStream<AgentLine>) {
        let asker = try #require(store.connections.asker(for: machine.id))
        let channel = RemoteAgentChannel(name: "another Zutto", kind: .linux, connection: asker, build: .tests)
        let connected = try await channel.connect()

        return (channel, connected.lines)
    }
}
#endif
