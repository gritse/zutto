//
//  PlayedAgent.swift
//  ZuttoEngineTests
//

import Foundation
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// Zutto on a played machine: the program that reaches its agent, as it is run on a
/// played link, carrying the catalog's protocol to an agent the shared library plays
/// (`FakeAgentChannel`). It reads the lines the engine sends, answers `hello`, and
/// hands requests to the agent and the agent's lines back, so that everything between
/// the store and the agent is the engine's own.
@MainActor
final class PlayedAgent {
    /// The agent: its catalog, what it tells beside it, and what happens there.
    let agent: FakeAgentChannel

    /// What it answers `hello` with, or `nil` for an agent that says nothing.
    var hello: CatalogReply? = PlayedAgent.hello()

    /// How the program that reaches it ends at once, in place of carrying anything:
    /// its status, and what it wrote to its standard error. `nil` for one that runs.
    var fails: (status: Int32, said: String)?

    /// What the program ends with when the agent ends the connection, as a real one
    /// does when its agent hands over or goes (`CatalogReply.handingOverStatus`).
    var statusWhenTheAgentEnds = CatalogReply.handingOverStatus

    /// What it answers when a phone wants to be told what happens there, and is asked for a
    /// message; as an agent from before there was that, where a test says nothing. `nil` for
    /// no answer.
    var answersPhones: (CatalogRequest) -> CatalogReply? = { .refused(id: $0.id, "unknown request") }

    /// The line each of its programs was run with, in order.
    private(set) var lines: [String] = []

    /// What it answers to what the app says of itself.
    var statusOfClients = SessionExitStatus.done

    /// The requests it was sent after `hello`, in order.
    private(set) var asked: [CatalogRequest] = []

    init(catalog: Catalog = Catalog(id: "C0000000-0000-4000-8000-000000000001")) {
        agent = FakeAgentChannel(catalog: catalog)
    }

    /// What an agent of this app's own versions says to `hello`.
    nonisolated static func hello(agent: Int? = 13, version: String? = "0.1.9", catalog: CatalogVersion? = .current, endsAtLogout: Bool? = nil) -> CatalogReply {
        var reply = CatalogReply.hello(
            build: nil,
            pid: 1,
            executable: "",
            order: agent.map { AgentOrder(number: $0, installed: 0) },
            catalog: "",
            version: version
        )

        reply.catalog = catalog
        reply.endsAtLogout = endsAtLogout

        return reply
    }

    /// Plays one run of the agent's program to its end.
    ///
    /// - Parameters:
    ///   - line: The line the program was run with.
    ///   - heard: What the program is sent, from its start.
    func serve(_ program: FakeSSHProgram, runWith line: String, hearing heard: AsyncStream<[UInt8]>) async {
        lines.append(line)

        if let fails {
            program.complain(fails.said)
            program.end(.exited(fails.status))

            return
        }

        // As over a network, the program says how it ended a moment after this side
        // closed it: whoever asks then waits for that word.
        program.holdItsEnd()

        var reader = DaemonLineReader(heard, maxLength: DaemonLineReader.longLength)

        guard case .line = await reader.next() else {
            program.end(.exited(SessionExitStatus.done))

            return
        }

        // An agent that says nothing is read on until this side gives it up: the
        // program that reaches it ends then, as its input did.
        guard let hello else {
            while case .line = await reader.next() {}

            program.end(.exited(SessionExitStatus.done))

            return
        }

        program.output(DaemonLine.encoded(hello))

        guard let connected = try? await agent.connect() else {
            program.end(.exited(SessionExitStatus.noSession))

            return
        }

        served += 1

        let number = served

        let telling = Task {
            for await line in connected.lines {
                switch line {
                case .event(let event): program.output(DaemonLine.encoded(event))
                case .reply(let reply): program.output(DaemonLine.encoded(reply))
                case .ended: break
                }
            }

            program.end(.exited(self.closedHere.contains(number) ? SessionExitStatus.done : self.statusWhenTheAgentEnds))
        }

        while case .line(let bytes) = await reader.next() {
            if let request = DaemonLine.decoded(CatalogRequest.self, from: bytes) {
                asked.append(request)

                guard request.client == nil else {
                    program.output(DaemonLine.encoded(CatalogReply(id: request.id, status: statusOfClients)))

                    continue
                }

                guard request.push == nil else {
                    if let reply = answersPhones(request) {
                        program.output(DaemonLine.encoded(reply))
                    }

                    continue
                }

                agent.send(request)
            }
        }

        // Its input ended: this side closed it, or the link went. A later program
        // may carry the agent's connection by now, which is not this one's to end.
        closedHere.insert(number)

        if served == number {
            agent.disconnect()
        }

        await telling.value
    }

    /// How many of its programs carried a connection, and which of those this side
    /// ended.
    private var served = 0
    private var closedHere: Set<Int> = []
}

/// The agents of the played machines, by the host each is reached at. A machine has
/// one from the first time its agent's program is run, unless the test took it away
/// (`none`): then the program is not found there.
@MainActor
final class PlayedAgents {
    private var agents: [String: PlayedAgent] = [:]
    private var missing: Set<String> = []

    /// The agent of the machine at this host, made when it is first asked for.
    subscript(host: String) -> PlayedAgent {
        if let agent = agents[host] {
            return agent
        }

        let agent = PlayedAgent(catalog: Catalog(id: "C0000000-0000-4000-8000-" + String(format: "%012d", agents.count + 1)))

        agents[host] = agent

        return agent
    }

    /// The machine at this host has no Zutto: its shell does not find the program.
    func none(at host: String) {
        missing.insert(host)
    }

    /// The machine at this host has Zutto, again.
    func some(at host: String) {
        missing.remove(host)
    }

    /// Plays whatever is run on a link to a machine, from the moment it starts: so
    /// that nothing it is sent is missed, what it hears is taken at once.
    nonisolated func play(on ssh: FakeSSHConnector) {
        ssh.play { [weak self] server, line, program in
            let heard = program.heard()

            Task { @MainActor in
                await self?.serve(program, at: server.host, runWith: line, hearing: heard)
            }
        }
    }

    private func serve(_ program: FakeSSHProgram, at host: String, runWith line: String, hearing heard: AsyncStream<[UInt8]>) async {
        // Only the agent's program is played: whatever else a test runs is its own.
        guard line.hasSuffix(" " + DaemonProgram.connectWord) || line.hasSuffix(" " + DaemonProgram.connectWord + "'") else {
            return
        }

        guard !missing.contains(host) else {
            program.complain("sh: zutto-session: not found\n")
            program.end(.exited(127))

            return
        }

        await self[host].serve(program, runWith: line, hearing: heard)
    }
}
