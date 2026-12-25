//
//  ConnectionBench.swift
//  ZuttoEngineTests
//

import CryptoKit
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoSSH

/// The owner of the connections with one machine's connection in it, the app in
/// front, on a played machine and on time that moves when the test says. What the
/// connection reports is kept, in order.
@MainActor
final class ConnectionBench {
    static let machine = Bench.machineID(1)

    let ssh = FakeSSHConnector()
    let timing = FakeRetryTiming()
    let connections: PhoneConnections

    /// This phone's key as the connections are told it.
    var key: PhoneConnection.Key

    /// Everything the owner said, in order.
    private(set) var actions: [ConnectionsAction] = []

    /// What the test has follow a report in the same pass, as the store's reducer
    /// answers one with effects before whoever reported goes on.
    var onReport: (ConnectionReport) -> Void = { _ in }

    /// The connection's number, which rises when the test has it made anew.
    private(set) var number = 1

    init(times: ConnectionTimes = ConnectionTimes()) {
        let signer = SSHSigner(p256: P256.Signing.PrivateKey())
        let asked = Asked()

        key = .ready(signer)

        connections = PhoneConnections(services: PhoneConnection.Services(
            ssh: ssh,
            limits: SSHLimits(),
            times: times,
            timing: timing,
            key: { asked.key() },
            hostKey: { _ in SSHHostKey.golden.line }
        ))

        // What is still under way when a test ends reaches a bench that is gone.
        asked.key = { [weak self] in
            self?.key ?? .awaited
        }

        connections.onAction = { [weak self] action in
            self?.actions.append(action)

            if case .reported(_, _, let report, _) = action {
                self?.onReport(report)
            }
        }

        connections.execute(.keep(request))
        connections.execute(.there)
    }

    /// Lets the connections ask the bench, which is made after them.
    private final class Asked {
        var key: () -> PhoneConnection.Key = { .awaited }
    }

    private var request: ConnectionRequest {
        ConnectionRequest(machine: Self.machine, connection: number, host: "workshop.example", port: 22, user: "me")
    }

    /// What the machine's connection reported, in order, whichever number it had.
    var reports: [ConnectionReport] {
        actions.compactMap { action in
            if case .reported(_, _, let report, _) = action {
                return report
            }

            return nil
        }
    }

    /// How often the owner said that every link it let go of is closed.
    var closings: Int {
        actions.count { $0 == .linksClosed }
    }

    /// A way to the machine for one who asks.
    func asker() -> PhoneAsker {
        connections.asker(for: Self.machine)!
    }

    /// The link that was made last.
    var link: FakeSSHLink {
        ssh.links.last!
    }

    /// Asks for the connection and has the machine take the login.
    ///
    /// - Returns: The link that was made, or the one there was.
    @discardableResult
    func open(_ asker: PhoneAsker) async -> FakeSSHLink {
        let made = ssh.links.count

        ssh.willAnswer(.loggedIn)

        let failure = await asker.whenOpen()

        #expect(failure == nil)
        #expect(ssh.links.count >= max(made, 1))

        return link
    }

    /// The app is left: the owner is told first, and then closes the links.
    func leave() {
        connections.execute(.away)
        connections.execute(.closeLinks)
    }

    /// Has the machine's record change: its connection is over, and another is kept.
    func renew() {
        connections.execute(.end(connection: number))
        number += 1
        connections.execute(.keep(request))
    }

    /// Lets what is under way on the main actor go on until something holds. The
    /// limit is only there so that a test that waits in vain ends: nothing is timed
    /// by it.
    func until(_ holds: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
        let isHeld = await eventually(within: .seconds(60), holds)

        #expect(isHeld, "what the test waited for did not happen", sourceLocation: sourceLocation)
    }

    /// Moves the time on once the wait the test means is the one under way: the one
    /// that was asked for as the `count`th, with those before it given up.
    func elapse(_ time: Duration, afterWaits count: Int, sourceLocation: SourceLocation = #_sourceLocation) async {
        await until({ timing.waits.count == count && timing.waiting == 1 }, sourceLocation: sourceLocation)

        timing.elapse(time)
    }
}
