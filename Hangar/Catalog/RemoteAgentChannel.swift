//
//  RemoteAgentChannel.swift
//  Hangar
//

import Foundation
import os
import HangarRelay

/// The connection to the Hangar Agent of another Mac, through `ssh` and the agent's
/// link there, which carries the catalog's protocol both ways as a pipe:
///
/// ```
/// ssh -S <master> … -- <destination> "$HOME/Library/Application Support/Hangar[.debug]/bin/hangar-session" connect
/// ```
///
/// It rides the machine's shared connection, which is made first (`RemoteConnecting`),
/// and reaches the agent of the build kind that asks. It says `hello` at once, as the
/// agent wants it within a few seconds of `connect` reaching it, and `connect` holds
/// the line while it waits for an agent that is handing over: the answer may take
/// that wait and the time `ssh` takes to reach the machine (`helloLimit`).
///
/// How `ssh` ended says why a Mac was not reached, or why a connection ended
/// (`trouble(of:said:)`): the link's statuses are its contract. The connection's lines
/// end with that reason (`AgentLine.ended`).
final class RemoteAgentChannel: AgentConnecting {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Remote")

    let machine: RemoteMachine

    /// The arguments `ssh` is started with.
    let arguments: [String]

    /// How long the agent has to answer `hello`: `connect` waits up to 30 seconds for
    /// an agent that hands over, and `ssh` up to 10 to reach the machine.
    let helloLimit: Duration

    /// How long `ssh` has to end once its pipes did, for its end to say why.
    static let endLimit = Duration.seconds(2)

    private let ssh: any SSHRunning
    private let connections: any RemoteConnecting
    private var transport: DescriptorTransport?

    init(
        machine: RemoteMachine,
        ssh: any SSHRunning,
        connections: any RemoteConnecting,
        commands: SSHCommandLine,
        build: SessionBuild,
        helloLimit: Duration = .seconds(45)
    ) {
        self.machine = machine
        self.ssh = ssh
        self.connections = connections
        self.helloLimit = helloLimit
        arguments = commands.connectAgent(of: build)
    }

    func connect() async throws(CatalogTrouble) -> AsyncStream<AgentLine> {
        disconnect()

        if let error = await connections.whenOpen(to: machine) {
            throw .notReached(Self.reason(of: error))
        }

        let child: SessionChild

        do throws(SessionLaunchError) {
            child = try ssh.bridge(arguments)
        } catch {
            throw .notReached(Self.reason(of: error))
        }

        let transport = DescriptorTransport(reading: child.reading, writing: child.writing, log: .app(logger, process: child.pid))

        transport.send(DaemonLine.encoded(CatalogRequest.hello()))

        do throws(CatalogTrouble) {
            try await AgentChannel.greet(on: transport, within: helloLimit)
        } catch {
            transport.close()

            // How `ssh` ended says more than an answer that did not come.
            let ending = await RemoteEnding.of(child, within: Self.endLimit)

            throw Self.trouble(of: ending.how, said: ending.said) ?? error
        }

        self.transport = transport

        let name = machine.name
        let (lines, continuation) = AsyncStream.makeStream(of: AgentLine.self)

        Task { [logger] in
            var reader = DaemonLineReader(transport.received, maxLength: DaemonLineReader.longLength)

            while case .line(let line) = await reader.next() {
                if let read = AgentLine(line) {
                    continuation.yield(read)
                }
            }

            transport.close()

            let ending = await RemoteEnding.of(child, within: Self.endLimit)
            let trouble = Self.trouble(of: ending.how, said: ending.said) ?? .connectionEnded

            logger.notice("The connection to Hangar Agent on \"\(name, privacy: .public)\" ended (\(String(describing: ending.how), privacy: .public))")

            continuation.yield(.ended(trouble))
            continuation.finish()
        }

        return lines
    }

    func send(_ request: CatalogRequest) {
        transport?.send(DaemonLine.encoded(request))
    }

    func disconnect() {
        transport?.close()
        transport = nil
    }

    /// What the way `ssh` ended says of the agent, as the link's statuses have it, or
    /// `nil` when it says nothing: it ended because its input did.
    nonisolated static func trouble(of ending: RemoteEnding, said: String) -> CatalogTrouble? {
        switch ending {
        case .exited(SessionExitStatus.done):
            nil

        case .exited(RemoteStatus.notFound), .exited(RemoteStatus.notRunnable):
            .notInstalled

        case .exited(SessionExitStatus.noSession):
            .agentNotRunning

        case .exited(SessionExitStatus.noAnswer), .exited(AgentBridge.endedByTheAgent):
            .handingOver

        case .exited(RemoteStatus.sshFailed), .cutShort, .unknown:
            .notReached(RemoteStatus.reason(in: said))

        case .exited(let status):
            .linkFailed(status: status, said: RemoteStatus.reason(in: said))
        }
    }

    /// Why `ssh` could not reach the machine, in words.
    private static func reason(of error: SessionLaunchError) -> String {
        guard case .hostNotReached(let reason) = error else {
            return error.message
        }

        return reason
    }
}
