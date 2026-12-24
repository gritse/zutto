//
//  AgentGreetingTextTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay

/// The version an agent says, as it is read from another machine, kept and shown.
struct AgentGreetingTextTests {
    @Test(arguments: [
        (AgentGreeting(agent: 11, version: "0.1.7"), String?.some("0.1.7 (11)")),
        (AgentGreeting(agent: 10), "build 10"),
        (AgentGreeting(agent: 12000), "build 12000"),
        (AgentGreeting(version: "0.2-beta.1"), "0.2-beta.1"),
        (AgentGreeting(), nil),
    ])
    func agentIsNamedByWhatItSays(greeting: AgentGreeting, text: String?) {
        #expect(greeting.versionText == text)
    }

    /// The log's words are written apart from the person's, and are the same.
    @Test(arguments: [
        (AgentGreeting(agent: 11, version: "0.1.7"), "0.1.7 (11)"),
        (AgentGreeting(agent: 10), "build 10"),
        (AgentGreeting(agent: 12000), "build 12000"),
        (AgentGreeting(version: "0.2-beta.1"), "0.2-beta.1"),
        (AgentGreeting(), "of no version it says"),
    ])
    func theLogNamesAnAgentAsThePersonReadsIt(greeting: AgentGreeting, text: String) {
        #expect(CatalogHandler.version(of: greeting) == text)
        #expect(CatalogHandler.version(of: greeting) == greeting.versionText ?? "of no version it says")
    }

    /// Another machine's agent chose the text.
    @Test(arguments: ["", " ", "0.1.7 ", "0.1\n7", "0.1.7\u{1B}[31m", "٠.١.٧", "🙂", String(repeating: "1", count: 33)])
    func whatIsNoVersionIsNone(version: String) {
        #expect(AgentGreeting(agent: 11, version: version) == AgentGreeting(agent: 11))
    }

    @Test func greetingHasTheVersionOfTheAnswer() throws {
        var hello = CatalogReply.hello(build: nil, pid: 1, executable: "/zutto-session", order: AgentOrder(number: 11, installed: 1), catalog: "", version: "0.1.7")

        #expect(AgentGreeting(hello) == AgentGreeting(agent: 11, version: "0.1.7"))

        hello.agentVersion = String(repeating: "7", count: 32)
        #expect(AgentGreeting(hello).version == hello.agentVersion)

        // An agent before 0.1.7.
        hello.agentVersion = nil
        #expect(AgentGreeting(hello) == AgentGreeting(agent: 11))
    }

    /// The agent may be another after a hand-over or an update.
    @Test func windowKeepsWhatTheAgentSaidLast() {
        typealias M = ListedMachineSamples

        var state = M.both()

        for greeting in [AgentGreeting(agent: 10), AgentGreeting(agent: 11, version: "0.1.7")] {
            workspacesReduce(state: &state, action: .catalog(.connected(M.mac, seed: M.seed, build: .tests, greeting: greeting)))

            #expect(state.catalog.machines[M.mac]?.greeting == greeting)
        }
    }
}
