//
//  RealFloodTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoSSH

/// A program that prints without end in the open tab, over a slow network.
///
/// They run only when `ZUTTO_ENGINE_AGENT` names the program to test with, as `RealTabTests`.
@MainActor
@Suite(.serialized, .enabled(if: RealAgent.program != nil, "ZUTTO_ENGINE_AGENT names no zutto-session to test against"), .timeLimit(.minutes(4)))
struct RealFloodTests {
    private static let shell = """
        #!/bin/sh
        export PS1='ready> '
        export HISTFILE=/dev/null
        cd /tmp
        exec /bin/sh -i

        """

    /// What the agent answers waits behind the output, for longer than an agent is silent that is
    /// gone. The terminal lives all the while, and takes what is typed.
    @Test func aMachineIsConnectedWhileAProgramFloodsASlowNetwork() async throws {
        let made = try await RealAgent(sessions: Self.shell)
        let network = try TestNetwork(before: made.sshd)
        let terminals = HeadlessTerminals()
        let (terminal, other) = try await made.tab(behind: network, in: terminals)

        try network.become("slow 150 25000")
        #expect(terminal.send("yes"))

        let begin = ContinuousClock.now

        while ContinuousClock.now - begin < .seconds(45) {
            try await Task.sleep(for: .milliseconds(100))

            #expect(made.machine.standing == .connected)
            #expect(terminal.takesInput)
            try #require(terminal.cover == nil)
        }

        try network.become("pass")
        #expect(terminal.press(.character("c"), with: .control))
        #expect(await made.eventually { terminals.newest?.printed.hasSuffix("ready> ") == true })
        #expect(terminals.shells.count == 1)

        other.disconnect()
        await made.end()
    }
}
#endif
