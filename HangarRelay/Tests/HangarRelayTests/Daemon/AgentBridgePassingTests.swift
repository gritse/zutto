//
//  AgentBridgePassingTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// `connect` once connected, in the test's process with pipes for the client: what
/// the client said reaches the agent, and the client's end is told to it; an agent
/// that never ends the connection is waited for a while, then left with 0; an agent
/// that ends first gives 76.
struct AgentBridgePassingTests {
    private static let hello = Array(#"{"ask":"hello","min_version":1,"version":1}"#.utf8) + [0x0A]

    @Test func agentThatNeverAnswersIsLeftAfterAWhileWithZero() async throws {
        let (agent, connection) = DescriptorPipes.socketPair()
        let input = DescriptorPipes.pipe()
        let output = DescriptorPipes.pipe()
        let times = AgentBridge.Times(afterInput: .milliseconds(300))

        defer {
            close(agent)
            close(output.reading)
        }

        _ = DescriptorPipes.write(Self.hello, to: input.writing)
        close(input.writing)

        let status = await AgentBridge.pass(connection, input: input.reading, output: output.writing, name: "t", times: times, log: .none)

        #expect(status == SessionExitStatus.done)
        #expect(await DescriptorPipes.read(Self.hello.count, from: agent) == Self.hello)
        #expect(await DescriptorPipes.readToEnd(of: agent).ended)
    }

    @Test func agentThatEndsFirstGives76AndWhatItSaidLastArrives() async throws {
        let (agent, connection) = DescriptorPipes.socketPair()
        let input = DescriptorPipes.pipe()
        let output = DescriptorPipes.pipe()

        defer {
            close(input.writing)
            close(output.reading)
        }

        _ = DescriptorPipes.write(Array("{\"event\":\"retiring\"}\n".utf8), to: agent)
        close(agent)

        let status = await AgentBridge.pass(connection, input: input.reading, output: output.writing, name: "t", times: AgentBridge.Times(), log: .none)

        #expect(status == AgentBridge.endedByTheAgent)
        #expect(await DescriptorPipes.readToEnd(of: output.reading).bytes == Array("{\"event\":\"retiring\"}\n".utf8))
    }
}
