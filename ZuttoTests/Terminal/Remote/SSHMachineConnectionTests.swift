//
//  SSHMachineConnectionTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The Mac's way to a machine, as what it makes of the things it is asked: the
/// machine's shared connection waited for, put in doubt and replaced, and a program run as an
/// `ssh` that rides it. `ssh` is a fake that starts nothing.
@MainActor
struct SSHMachineConnectionTests {
    private static let mac = RemoteMachine.sampleMac()
    private static let socket = "/tmp/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"

    /// - Parameter commands: The argument lists for the machine, or `nil` for those
    ///   the app makes for it.
    private func connection(ssh: FakeSSH, connections: any RemoteConnecting, commands: SSHCommandLine? = nil) -> SSHMachineConnection {
        SSHMachineConnection(machine: Self.mac, ssh: ssh, connections: connections, commands: commands ?? SSHCommandLine(for: Self.mac))
    }

    @Test func theSharedConnectionOfItsMachineIsWaitedForPutInDoubtAndReplaced() async {
        let connections = FakeRemoteConnections()
        let connection = connection(ssh: FakeSSH(), connections: connections)

        #expect(await connection.whenOpen() == nil)

        connection.doubt()
        connection.replace()

        #expect(connections.calls == [.whenOpen(Self.mac), .doubt(Self.mac), .replace(Self.mac)])

        #expect(connection.number == nil)

        connections.numbers[Self.mac.id] = 2

        #expect(connection.number == 2)
    }

    @Test func whyTheSharedConnectionCouldNotBeMadeIsHandedOn() async {
        let connections = FakeRemoteConnections()
        let failure = SessionLaunchError.hostNotReached(reason: "Permission denied (publickey)")

        connections.failures[Self.mac.id] = failure

        #expect(await connection(ssh: FakeSSH(), connections: connections).whenOpen() == failure)
    }

    /// A program is an `ssh` of its own with the command's words behind the
    /// destination, and an `ssh` that cannot be started is why none was run.
    @Test(arguments: [AgentCommand.connect(on: .mac, of: .tests), .attach(socket, on: .mac, of: .tests)])
    func aProgramIsAnSSHWithTheCommandsWordsBehindTheDestination(command: AgentCommand) async {
        let ssh = FakeSSH()
        let connections = FakeRemoteConnections()
        let connection = connection(ssh: ssh, connections: connections)

        await #expect(throws: ssh.bridgeFailure) {
            _ = try await connection.run(command)
        }

        #expect(ssh.calls == [.bridge(SSHCommandLine(for: Self.mac).agent(command))])
        #expect(connections.calls.isEmpty)
    }

    /// The Mac keeps to what a doubt means: it ends nothing, and the next to wait for
    /// the connection has it proven with a command that goes through it, and does not
    /// leave it at `ssh`'s word on this Mac that it is there. One that answers is kept.
    @Test func aDoubtEndsNothingAndTheNextWaitProvesTheSharedConnection() async throws {
        let folder = try TemporaryFolder()
        let ssh = FakeSSH()
        let commands = SSHCommandLine(
            controlPath: SSHControlPath(folder: folder.url.path + "/zutto-ssh", name: "0123456789abcdef"),
            destination: Self.mac.destination,
            kind: .mac
        )
        let connection = connection(ssh: ssh, connections: SSHConnections(ssh: ssh) { _ in commands }, commands: commands)

        #expect(await connection.whenOpen() == nil)
        #expect(await connection.whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.check])

        connection.doubt()

        #expect(ssh.calls.count == 2)

        #expect(await connection.whenOpen() == nil)
        #expect(ssh.runs == [commands.open, commands.check, commands.check, commands.prove])
        #expect(ssh.spawns.isEmpty)
        #expect(connection.number == 1)
    }
}
