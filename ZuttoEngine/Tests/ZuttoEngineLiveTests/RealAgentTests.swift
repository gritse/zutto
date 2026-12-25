//
//  RealAgentTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// A machine's agent for real: the engine's public interface against Zutto's own
/// agent, built from this checkout, behind an `sshd` of the test's own on 127.0.0.1.
/// The test starts the agent on a socket and with a catalog of its own, and ends it
/// (`RealAgent`): no Zutto that is installed, and no session of anybody's, is near.
///
/// They run only when `ZUTTO_ENGINE_AGENT` names the program to test with, a
/// `zutto-session` built for this Mac, as Xcode's target of that name is, and say that
/// they were left out otherwise.
@MainActor
@Suite(.serialized, .enabled(if: RealAgent.program != nil, "ZUTTO_ENGINE_AGENT names no zutto-session to test against"), .timeLimit(.minutes(3)))
struct RealAgentTests {
    private let made: RealAgent

    init() async throws {
        made = try await RealAgent()
    }

    private var machine: Machine {
        made.machine
    }

    private var followed: MachineCatalog? {
        made.store.state.catalog?.machines[machine.id.catalog]
    }

    /// The machine is connected once the agent answered, and the agent says which
    /// one it is. Ended, as by an update there or a restart of the machine, it is
    /// tried again by itself, and followed again once it runs: on the link there
    /// was, with the list it had.
    @Test func aMachineIsConnectedToItsAgentAndFollowsItAgainAfterItEnded() async throws {
        try await made.connect()

        #expect(machine.standing == .connected)
        #expect(followed?.greeting?.agent == RealAgent.number)
        #expect(followed?.mirror != nil)

        let first = try await made.agentProcess()
        let shown = followed?.mirror

        // The same agent answers whoever asks again.
        #expect(try await made.agentProcess() == first)
        #expect(made.sshd.logins == 1)

        await made.stopAgent()

        #expect(await made.eventually { machine.standing != .connected })

        // Nothing answers there for a while: the machine says that Zutto is not reached, and goes on trying.
        #expect(await made.eventually {
            if case .troubled(let trouble) = machine.standing {
                return trouble.stage == .agent && trouble.isTriedAgain
            }

            return false
        })

        #expect(followed?.mirror == shown)

        try await made.startAgent()

        #expect(await made.eventually(within: .seconds(60)) { machine.standing == .connected })
        #expect(try await made.agentProcess() != first)
        #expect(followed?.mirror?.id == shown?.id)
        #expect(made.sshd.logins == 1)

        await made.end()
    }

    /// The live list: the machine's list appears, empty, as its Zutto has nothing
    /// open; and what another Zutto does there shows here: a workspace and a tab
    /// opened, the tab's title and what its program reports, with since when, a tab
    /// renamed, moved and closed. Each thing is one object under one id throughout.
    @Test func whatAnotherZuttoDoesOnTheMachineShowsHere() async throws {
        try await made.connect()

        #expect(machine.items == [])
        #expect(machine.workspaces == [])
        #expect(machine.counts == TabCounts(tabs: 0))

        let other = try await made.anotherZutto()
        let workspace = UUID().uuidString
        let first = UUID().uuidString
        let second = UUID().uuidString

        // A workspace with a tab.
        other.channel.send(.create(id: 1, CatalogWorkspace(id: workspace, number: 1, name: "Work", icon: "hammer", color: "blue")))
        other.channel.send(.create(id: 2, session: first, in: workspace, name: "build"))

        #expect(await made.eventually { machine.workspaces?.first?.tabs.count == 1 })

        let work = try #require(machine.workspaces?.first)
        let build = try #require(work.tabs.first)

        #expect(machine.items == [.workspace(work)])
        #expect(work.label == "Work" && work.icon == "hammer" && work.color == .blue)
        #expect(build.label == "build")
        #expect(build.phase == .running)
        #expect(made.store.tab(build.id) === build)
        #expect(made.store.workspace(work.id) === work)

        // The program in the tab reports that it needs the person, as Claude Code does, and the agent
        // tells since when, by its own clock, which is this Mac's here.
        #expect(await made.eventually { build.signal == .needsYou })
        #expect(build.runsClaudeCode)
        #expect(work.signal == .needsYou && work.runsClaudeCode)
        #expect(machine.counts == TabCounts(tabs: 1, [.needsYou: 1]))
        #expect(made.store.counts == machine.counts)
        #expect(made.store.tabsWithNews == [build])

        let since = try #require(build.signalSince)

        #expect(abs(since.timeIntervalSinceNow) < 120)

        // What runs in it, as the agent sees it from outside.
        #expect(await made.eventually { build.running == .program("sleep") })
        #expect(build.directory?.isEmpty == false)

        // A second tab, without a name: it is called by its terminal's title once the agent told that.
        other.channel.send(.create(id: 3, session: second, in: workspace))

        #expect(await made.eventually { work.tabs.count == 2 && work.tabs[1].label == "building" })

        let building = work.tabs[1]

        #expect(building.name == nil)

        // Renamed, moved and closed there.
        other.channel.send(.rename(id: 4, session: first, to: "tests"))

        #expect(await made.eventually { build.label == "tests" })
        #expect(build.name == "tests")

        other.channel.send(.move(id: 5, workspace: workspace, session: second, to: 0))

        #expect(await made.eventually { work.tabs == [building, build] })

        other.channel.send(.close(id: 6, session: second))

        #expect(await made.eventually { made.store.tab(building.id) == nil })
        #expect(work.tabs == [build])
        #expect(building.label == "building")
        #expect(machine.counts.tabs == 1)

        // The same objects, after the app was left and returned to.
        made.store.enteredBackground()

        #expect(await made.eventually { !made.background.isHeld })

        made.store.becameActive()

        #expect(await made.eventually { machine.standing == .connected })
        #expect(machine.workspaces == [work])
        #expect(work.tabs == [build])
        #expect(await made.eventually { build.signal == .needsYou })

        // The workspace is closed there, with its tab: nothing is open.
        let again = try await made.anotherZutto()

        again.channel.send(.close(id: 7, workspace: workspace))

        #expect(await made.eventually { machine.items == [] })
        #expect(made.store.tab(build.id) == nil)
        #expect(made.store.tabsWithNews.isEmpty)

        other.channel.disconnect()
        again.channel.disconnect()
        await made.end()
    }

    /// The app is left and returned to: the agent runs on, the list is as it was, and
    /// one login was made for each time in front.
    @Test func leavingAndReturningFindsTheSameAgent() async throws {
        try await made.connect()

        let agent = try await made.agentProcess()
        let shown = followed?.mirror

        made.store.enteredBackground()

        #expect(await made.eventually { !made.background.isHeld })
        #expect(machine.standing == .connecting(.reaching))
        #expect(followed?.mirror == shown)

        made.store.becameActive()

        #expect(await made.eventually { machine.standing == .connected })
        #expect(made.sshd.logins == 2)
        #expect(try await made.agentProcess() == agent)
        #expect(followed?.mirror == shown)

        await made.end()
    }

    /// A machine without Zutto says so, and is connected once Zutto is installed
    /// there and the person asks; taken away again, it says so at the next try.
    @Test func aMachineWithoutZuttoSaysSoUntilItIsInstalled() async throws {
        try made.sshd.uninstallAgent()
        try await made.add()

        #expect(await made.eventually { machine.standing == .troubled(Trouble(.agentMissing)) })

        try made.installAgent()
        made.store.tryAgain(machine.id)

        #expect(await made.eventually { machine.standing == .connected })

        // Taken away again with its agent ended, it is tried by itself, and found missing.
        try made.sshd.uninstallAgent()
        await made.end()

        #expect(await made.eventually { machine.standing == .troubled(Trouble(.agentMissing)) })
        #expect(made.sshd.logins == 1)
    }

    /// An agent of a version this app does not speak, played by a script in the
    /// agent's place that answers `hello` as a newer and as an older Zutto would:
    /// the machine says which of the two has to be updated, and is not tried again
    /// by itself.
    @Test(arguments: [
        (version: 99, least: 98, kind: Trouble.Kind.thisAppTooOld),
        (version: 2, least: 2, kind: Trouble.Kind.agentTooOld),
    ])
    func anAgentOfAnotherVersionSaysWhichSideIsToBeUpdated(version: Int, least: Int, kind: Trouble.Kind) async throws {
        try made.sshd.install(agentScript: """
            #!/bin/sh
            read hello
            printf '%s\\n' '{"agent":99,"agent_version":"9.9.9","catalog":{"min_version":\(least),"version":\(version)},"daemon":3}'
            cat > /dev/null
            """)

        try await made.add()

        #expect(await made.eventually { machine.standing == .troubled(Trouble(kind)) })

        try await Task.sleep(for: .seconds(2))

        #expect(machine.standing == .troubled(Trouble(kind)))
        #expect(made.sshd.logins == 1)
    }

    /// A program in the agent's place that the machine cannot run, and one that is
    /// from before the agent: each says what is wrong, at the stage of the agent.
    @Test(arguments: [
        (script: "", kind: Trouble.Kind.agentMissing),
        (script: "#!/bin/sh\necho 'usage: zutto-session start|serve|connect|end' >&2\nexit 64\n", kind: Trouble.Kind.agentTooOld),
        (script: "#!/bin/sh\necho 'zutto-session: the catalog cannot be read' >&2\nexit 69\n", kind: Trouble.Kind.agentFailed),
    ])
    func aProgramThatIsNoAgentSaysWhatIsWrong(script: String, kind: Trouble.Kind) async throws {
        try made.sshd.install(agentScript: script)
        try await made.add()

        #expect(await made.eventually {
            if case .troubled(let trouble) = machine.standing {
                return trouble.kind == kind && trouble.stage == .agent
            }

            return false
        })

        #expect(made.sshd.logins == 1)
    }
}
#endif
