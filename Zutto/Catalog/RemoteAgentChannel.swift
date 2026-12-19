//
//  RemoteAgentChannel.swift
//  Zutto
//

import Foundation
import os
import ZuttoRelay

/// The connection to the agent of a machine in the list, through `ssh` and the agent's
/// program there, which carries the catalog's protocol both ways as a pipe: on a Mac
/// Zutto Agent's link, on Linux `zutto-session` (`SSHCommandLine+Agent.swift`):
///
/// ```
/// ssh -S <master> … -- <destination> "$HOME/Library/Application Support/Zutto[.debug]/bin/zutto-session" connect
/// ssh -S <master> … -- <destination> 'sh -c … exec env ZUTTO_AGENT_KIND=[debug] "$p" connect'
/// ```
///
/// It rides the machine's shared connection, which is made first (`RemoteConnecting`),
/// and reaches the agent of the build kind that asks. It says `hello` at once, as the
/// agent wants it within a few seconds of `connect` reaching it, and `connect` holds
/// the line while it waits for an agent that is handing over: the answer may take
/// that wait and the time `ssh` takes to reach the machine (`helloLimit`).
///
/// How `ssh` ended says why a machine was not reached, when no answer came, or why a
/// connection ended (`RemoteAgentChannel+Ending`): the program's statuses are its
/// contract. A connection's lines end with that reason when there is one
/// (`AgentLine.ended`).
final class RemoteAgentChannel: AgentConnecting {
    let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Remote")

    let machine: RemoteMachine

    /// The arguments `ssh` is started with.
    let arguments: [String]

    /// How long the agent has to answer `hello`, more than `connect` may hold the line
    /// for: on a Mac it waits up to 30 seconds for an agent that hands over; on Linux
    /// it may ask the agent that runs for its build (3), start a newer one and wait
    /// for it to take the catalog over (40), and that one's first answer may ask
    /// logind (2).
    let helloLimit: Duration

    /// How long `ssh` has to end once its pipes did, for its end to say why. Not
    /// ended by then, nothing is known of it.
    let endLimit: Duration

    let ssh: any SSHRunning
    let connections: any RemoteConnecting
    private var transport: DescriptorTransport?

    init(
        machine: RemoteMachine,
        ssh: any SSHRunning,
        connections: any RemoteConnecting,
        commands: SSHCommandLine,
        build: SessionBuild,
        helloLimit: Duration = .seconds(60),
        endLimit: Duration = .seconds(2)
    ) {
        self.machine = machine
        self.ssh = ssh
        self.connections = connections
        self.helloLimit = helloLimit
        self.endLimit = endLimit
        arguments = commands.connectAgent(of: build)
    }

    func connect() async throws(CatalogTrouble) -> ConnectedAgent {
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

        let greeting: AgentGreeting

        do throws(CatalogTrouble) {
            greeting = try await AgentChannel.greet(on: transport, within: helloLimit)

            // A Linux machine's agent says its build, which this Zutto needs at
            // least so new.
            if machine.kind == .linux, LinuxAgent.isTooOld(greeting) {
                throw .tooOld
            }
        } catch {
            transport.close()

            let trouble = await troubleBeforeHello(error, of: child)

            // A Linux machine's agent that is older is said as too old, with where to
            // take the current one from.
            throw machine.kind == .linux && trouble == .olderVersion ? .tooOld : trouble
        }

        self.transport = transport

        let (lines, continuation) = AsyncStream.makeStream(of: AgentLine.self)

        Task {
            var reader = DaemonLineReader(transport.received, maxLength: DaemonLineReader.longLength)

            while case .line(let line) = await reader.next() {
                if let read = AgentLine(line) {
                    continuation.yield(read)
                }
            }

            transport.close()

            // Said only when `ssh`'s end says something: else the handler knows best.
            if let trouble = await troubleAtEnd(of: child) {
                continuation.yield(.ended(trouble))
            }

            continuation.finish()
        }

        return ConnectedAgent(greeting: greeting, lines: lines)
    }

    func send(_ request: CatalogRequest) {
        transport?.send(DaemonLine.encoded(request))
    }

    func disconnect() {
        transport?.close()
        transport = nil
    }

    /// The shared connection it rode answered nothing either: the next try has it
    /// made anew, through a command that a dead connection does not answer.
    func giveUp() {
        connections.doubt(machine)
        disconnect()
    }

    /// Why `ssh` could not reach the machine, in words.
    static func reason(of error: SessionLaunchError) -> String {
        guard case .hostNotReached(let reason) = error else {
            return error.message
        }

        return reason
    }
}
