//
//  RemoteAgentChannel.swift
//  Zutto
//

import Foundation
import os
import ZuttoProtocol

/// The connection to the agent of a machine in the list, through the app's way to the
/// machine (`MachineConnection`) and the agent's program there, which carries the
/// catalog's protocol both ways as a pipe: on a Mac Zutto Agent's link, on Linux
/// `zutto-session` (`AgentCommand`). On the Mac the way is `ssh`
/// (`RemoteAgentChannel+SSH.swift`, `SSHMachineConnection`):
///
/// ```
/// ssh -S <master> … -- <destination> "$HOME/Library/Application Support/Zutto[.debug]/bin/zutto-session" connect
/// ssh -S <master> … -- <destination> 'sh -c … exec env ZUTTO_AGENT_KIND=[debug] "$p" connect'
/// ```
///
/// It rides the machine's connection, which is there first (`whenOpen`), and reaches
/// the agent of the build kind that asks. It says `hello` at once, as the agent wants
/// it within a few seconds of `connect` reaching it, and `connect` holds the line
/// while it waits for an agent that is handing over: the answer may take that wait
/// and the time it takes to reach the machine (`helloLimit`).
///
/// How the program ended says why a machine was not reached, when no answer came, or
/// why a connection ended (`RemoteAgentChannel+Ending`): the program's statuses are
/// its contract. A connection's lines end with that reason when there is one
/// (`AgentLine.ended`).
public final class RemoteAgentChannel: AgentConnecting {
    let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Remote")

    /// The machine's name, for the log.
    let name: String

    /// What the machine is, which chooses the agent's program and how its end reads.
    let kind: RemoteMachineKind

    /// The words the machine's agent is run with.
    let command: AgentCommand

    /// How long the agent has to answer `hello`, more than `connect` may hold the line
    /// for: on a Mac it waits up to 30 seconds for an agent that hands over; on Linux
    /// it may ask the agent that runs for its build (3), start a newer one and wait
    /// for it to take the catalog over (40), and that one's first answer may ask
    /// logind (2).
    let helloLimit: Duration

    /// How long the program has to end once its pipes did, for its end to say why.
    /// Not ended by then, nothing is known of it.
    let endLimit: Duration

    /// Whether a connection that was given up ends without a word at once. Otherwise
    /// its program has `endLimit` to say why, though whoever gave it up knows.
    private let endsAtOnceWhenGivenUp: Bool

    /// The way to the machine.
    let connection: any MachineConnection

    private var transport: (any WireTransport)?

    /// How many connections to the agent were asked for, which one was given up last,
    /// and which of the machine's connections the last one rode
    /// (`MachineConnection.number`).
    private var connects = 0
    private var givenUp: Int?
    private var rode: Int?

    /// - Parameters:
    ///   - name: The machine's name, for the log.
    ///   - connection: The way to the machine, which the agent's program is run on.
    ///   - build: The build kind whose agent is reached.
    ///   - endsAtOnceWhenGivenUp: Whether a connection that was given up ends without
    ///     waiting for its program to say why.
    public init(
        name: String,
        kind: RemoteMachineKind,
        connection: any MachineConnection,
        build: SessionBuild,
        helloLimit: Duration = .seconds(60),
        endLimit: Duration = .seconds(2),
        endsAtOnceWhenGivenUp: Bool = false
    ) {
        self.name = name
        self.kind = kind
        self.connection = connection
        self.helloLimit = helloLimit
        self.endLimit = endLimit
        self.endsAtOnceWhenGivenUp = endsAtOnceWhenGivenUp
        command = .connect(on: kind, of: build)
    }

    public func connect() async throws(CatalogTrouble) -> ConnectedAgent {
        try await connect { _ in }
    }

    public func connect(onReached: (_ isSameConnection: Bool) -> Void) async throws(CatalogTrouble) -> ConnectedAgent {
        disconnect()
        connects += 1

        let mine = connects

        if let error = await connection.whenOpen() {
            throw Self.trouble(of: error)
        }

        // Whoever asked was stopped while the way to the machine was being made: the
        // agent's program is not run for them. A try that began meanwhile waited for
        // the same way, and runs it once.
        guard !Task.isCancelled else {
            throw .connectionEnded
        }

        let number = connection.number

        onReached(number != nil && number == rode)
        rode = number

        let program: any MachineProgram

        do throws(SessionLaunchError) {
            program = try await connection.run(command)
        } catch {
            throw Self.trouble(of: error)
        }

        let transport = program.transport

        transport.send(DaemonLine.encoded(CatalogRequest.hello()))

        let greeting: AgentGreeting

        do throws(CatalogTrouble) {
            greeting = try await AgentGreeting.read(from: transport, within: helloLimit)

            // A Linux machine's agent says its build, which this Zutto needs at
            // least so new.
            if kind == .linux, LinuxAgent.isTooOld(greeting) {
                throw .tooOld
            }
        } catch {
            transport.close()

            // Given up meanwhile: what its program says is about a connection that was
            // replaced since, and puts no other in doubt.
            guard givenUp != mine || !endsAtOnceWhenGivenUp else {
                throw error
            }

            let trouble = await troubleBeforeHello(error, of: program)

            // A Linux machine's agent that is older is said as too old, with where to
            // take the current one from.
            throw kind == .linux && trouble == .olderVersion ? .tooOld : trouble
        }

        // Stopped while the agent answered: another try may have its connection by now.
        guard !Task.isCancelled else {
            transport.close()

            throw .connectionEnded
        }

        self.transport = transport

        // The lines end with why only when the program's end says something: else the
        // handler knows best, as it does of a connection it gave up.
        let lines = AgentLine.lines(of: transport) { [self] in
            guard givenUp != mine || !endsAtOnceWhenGivenUp else {
                return nil
            }

            return await troubleAtEnd(of: program)
        }

        return ConnectedAgent(greeting: greeting, lines: lines)
    }

    public func send(_ request: CatalogRequest) {
        transport?.send(DaemonLine.encoded(request))
    }

    public func disconnect() {
        transport?.close()
        transport = nil
    }

    /// The machine's connection it rode answered nothing either: it is in doubt, and
    /// the next try has it proven before it is used (`MachineConnection.doubt`).
    public func giveUp() {
        givenUp = connects
        connection.doubt()
        disconnect()
    }

    /// The machine's connection it rode is dead, or the one being made was begun before
    /// the sleep: the next try has another made (`MachineConnection.replace`).
    public func giveUpAsDead() {
        givenUp = connects
        connection.replace()
        disconnect()
    }

    /// Why the machine was not reached, as its way said it. A way that waits for the
    /// person stays that, with what it waits for, so that it is not tried again by
    /// itself; every other failure is a machine not reached, in words.
    static func trouble(of error: SessionLaunchError) -> CatalogTrouble {
        guard case .needsThePerson(let reason) = error else {
            return .notReached(reason(of: error))
        }

        return .needsThePerson(reason)
    }

    /// Why the machine could not be reached, in words.
    static func reason(of error: SessionLaunchError) -> String {
        guard case .hostNotReached(let reason) = error else {
            return error.message
        }

        return reason
    }
}
