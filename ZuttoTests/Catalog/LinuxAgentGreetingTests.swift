//
//  LinuxAgentGreetingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a Linux machine's agent says of itself in its answer to `hello`: whether the
/// sessions there end at logout, which the machine's header warns of while nothing
/// else is wrong.
@MainActor
struct LinuxAgentGreetingTests {
    private typealias M = ListedMachineSamples

    @Test func theGreetingIsWhatHelloSays() {
        var hello = CatalogReply.hello(build: nil, pid: 1, executable: "/usr/local/bin/zutto-session", order: AgentOrder(number: 6, installed: 1), catalog: "")

        #expect(AgentGreeting(hello) == AgentGreeting(agent: 6, endsAtLogout: false))

        hello.endsAtLogout = true

        #expect(AgentGreeting(hello) == AgentGreeting(agent: 6, endsAtLogout: true))
    }

    // MARK: The header

    /// Connected, an agent that says its sessions end at logout has the header warn
    /// of it, and a trouble of the connection comes before it; connected again to
    /// one that does not say it, the warning goes.
    @Test func theHeaderWarnsThatTheSessionsEndAtLogout() {
        var state = M.both()

        #expect(M.section(state)?.warning == nil)

        workspacesReduce(state: &state, action: .catalog(.connected(M.mac, seed: M.seed, build: .tests, endsAtLogout: true)))
        workspacesReduce(state: &state, action: .catalog(.replied(M.mac, .done(id: 2, revision: 3))))

        let warning = M.section(state)?.warning

        #expect(state.catalog.machines[M.mac]?.phase == .ready)
        #expect(warning?.contains("Sessions on Work end when you log out there") == true)
        #expect(warning?.contains("Keeping sessions after logout, and starting at boot") == true)

        state.catalog.machines[M.mac]?.phase = .unreachable(.noReply)

        #expect(M.section(state)?.warning?.contains(CatalogTrouble.noReply.reason) == true)
        #expect(M.section(state)?.warning?.contains("log out") == false)

        state.catalog.machines[M.mac]?.phase = .connecting

        #expect(M.section(state)?.warning == nil)

        workspacesReduce(state: &state, action: .catalog(.connected(M.mac, seed: M.seed, build: .tests)))
        state.catalog.machines[M.mac]?.phase = .ready

        #expect(M.section(state)?.warning == nil)
    }
}
