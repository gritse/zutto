//
//  NoServerTests.swift
//  Zutto
//

import Testing
import ZuttoSSH

/// What is said when no connection is made at all. No server is needed, so these run
/// on a Mac and in the Simulator alike.
@Suite(.timeLimit(.minutes(1)))
struct NoServerTests {
    private func trouble(connectingTo host: String, port: Int, limits: SSHLimits = .short) async -> (SSHTrouble?, Duration) {
        let server = SSHServer(host: host, port: port, user: "somebody", hostKey: .another())
        let start = ContinuousClock.now

        do {
            let link = try await SSHConnector().link(to: server, as: .fresh(), limits: limits)

            link.close()

            return (nil, ContinuousClock.now - start)
        } catch {
            return (error, ContinuousClock.now - start)
        }
    }

    /// The machine the test runs on, where nobody listens on this port: said at once,
    /// not when the limit runs out.
    @Test func aClosedPortIsRefusedAtOnce() async {
        let (trouble, time) = await trouble(connectingTo: "127.0.0.1", port: 2)

        #expect(trouble == .refused)
        #expect(time < .seconds(2))
    }

    @Test func aNameNobodyKnowsIsAnUnknownName() async {
        let (trouble, time) = await trouble(connectingTo: "no-such-machine.invalid", port: 22)

        #expect(trouble == .unknownName)
        #expect(time < .seconds(3))
    }

    /// An address of the range kept for documentation, which no machine has.
    @Test func anAddressNobodyAnswersAtIsNoAnswerWhenTheLimitRunsOut() async {
        let (trouble, time) = await trouble(connectingTo: "192.0.2.1", port: 22, limits: SSHLimits(connecting: .seconds(2)))

        #expect(trouble == .noAnswer)
        #expect(time >= .seconds(1) && time < .seconds(4))
    }

    /// Whoever asked and went away ends the attempt: nothing goes on connecting.
    @Test func anAttemptEndsWithTheTaskThatMadeIt() async {
        let attempt = Task {
            await trouble(connectingTo: "192.0.2.1", port: 22, limits: SSHLimits(connecting: .seconds(30)))
        }

        try? await Task.sleep(for: .milliseconds(200))
        attempt.cancel()

        let (trouble, time) = await attempt.value

        #expect(trouble == .cancelled)
        #expect(time < .seconds(2))
    }
}
