//
//  StoreAgentTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// A machine's agent through the store, on played machines whose Zutto the shared
/// library plays: how a machine comes to be connected, what a screen is told of an
/// agent that is not reached, what the app's leaving and return do in each phase of
/// following one, and what is kept from the shared library's part of the state.
@MainActor
@Suite(.timeLimit(.minutes(2)))
struct StoreAgentTests {
    private let bench = Bench()

    private static let host = "workshop.example"

    /// Zutto on the one machine of these tests.
    private var agent: PlayedAgent {
        bench.agents[Self.host]
    }

    /// A store with the app in front and one machine, whose login the test answers.
    private func listed(_ draft: MachineDraft = .sample()) async throws -> (store: ZuttoStore, machine: Machine) {
        let store = await bench.store()
        let id = try #require(store.addAndSave(draft))

        #expect(await eventually { bench.ssh.held == 1 })

        return (store, try #require(store.machine(id)))
    }

    /// The same, with the machine logged in to: what its agent says is the test's.
    private func loggedIn(_ draft: MachineDraft = .sample()) async throws -> (store: ZuttoStore, machine: Machine) {
        let (store, machine) = try await listed(draft)

        bench.ssh.answer(.loggedIn)

        return (store, machine)
    }

    private func followed(_ machine: Machine, in store: ZuttoStore) -> MachineCatalog? {
        store.state.catalog?.machines[machine.id.catalog]
    }

    private func phase(of machine: Machine, in store: ZuttoStore) -> ConnectionPhase? {
        store.state.connections.records[machine.id]?.phase
    }

    // MARK: Connected

    /// A machine is being reached, then its agent is being connected to, and it is
    /// connected once the agent answered what it was asked first. The agent is
    /// reached by the words of the machine's system, of the app's build kind, and
    /// this run is called to it what the keychain keeps.
    @Test(arguments: [MachineSystem.linux, .mac])
    func aMachineIsConnectedOnceItsAgentAnswered(system: MachineSystem) async throws {
        agent.hello = PlayedAgent.hello(agent: 13, version: "0.1.9", endsAtLogout: system == .linux)

        let (store, machine) = try await listed(.sample(system: system))

        #expect(machine.standing == .connecting(.reaching))
        #expect(machine.agentVersion == nil)
        #expect(!machine.endsAtLogout)
        #expect(store.state.catalog?.zutto == Bench.id(1).uuidString)

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(machine.agentVersion == "0.1.9")
        #expect(machine.endsAtLogout == (system == .linux))
        #expect(followed(machine, in: store)?.phase == .ready)
        #expect(followed(machine, in: store)?.mirror?.id == agent.agent.catalog?.id)

        // One program on the one link, run with the agent's words for a Debug build.
        #expect(bench.ssh.asked.count == 1)
        #expect(agent.lines.count == 1)

        let line = try #require(agent.lines.first)

        switch system {
        case .linux:
            #expect(line.hasPrefix("sh -c "))
            #expect(line.contains("zutto-session"))
            #expect(line.contains("ZUTTO_AGENT_KIND=debug"))

        case .mac:
            #expect(line == "\"$HOME/Library/Application Support/Zutto.debug/bin/zutto-session\" connect")
        }

        // Asked first: everything from the start.
        #expect(agent.asked.first?.ask == CatalogRequest.subscribeWord)
        #expect(agent.asked.first?.since == 0)
    }

    /// What the app is says whose agents it reaches.
    @Test func whatTheAppIsSaysWhoseAgentsItReaches() async throws {
        let store = await bench.store()

        #expect(store.build == AppBuild(version: "0.1.9", number: "1", commit: "b37838e9", reachesDebugAgents: true))
        #expect(store.build.agents == .debug)
        #expect(AppBuild(version: "1", number: "2", reachesDebugAgents: false).agents == .release)

        let debug = AppBuild(
            info: ["CFBundleShortVersionString": "0.1.9", "CFBundleVersion": "7"],
            identifier: "com.secfolder.Zutto.debug.EngineDemo",
            commit: "b37838e9 a commit\nmore\n"
        )

        #expect(debug == AppBuild(version: "0.1.9", number: "7", commit: "b37838e9 a commit", reachesDebugAgents: true))
        #expect(AppBuild(info: [:], identifier: "com.secfolder.Zutto", commit: " \n") == AppBuild(version: "", number: "", reachesDebugAgents: false))
        #expect(AppBuild(info: [:], identifier: nil, commit: nil) == AppBuild(version: "", number: "", reachesDebugAgents: false))
    }

    /// The app that is released reaches the person's own Zuttos, and a Debug build those of Debug builds alone: each by
    /// the words that the Mac app of the same kind reaches a machine's agent with.
    @Test(arguments: [
        ("com.secfolder.Zutto", "/Zutto/", "ZUTTO_AGENT_KIND= "),
        ("com.secfolder.Zutto.debug", "/Zutto.debug/", "ZUTTO_AGENT_KIND=debug "),
        ("com.secfolder.Zutto.EngineDemo", "/Zutto/", "ZUTTO_AGENT_KIND= "),
        ("com.secfolder.Zutto.debug.EngineDemo", "/Zutto.debug/", "ZUTTO_AGENT_KIND=debug "),
    ])
    func eachBuildReachesTheAgentsOfItsKind(identifier: String, folderOnAMac: String, kindOnLinux: String) {
        let agents = AppBuild(info: [:], identifier: identifier, commit: nil).agents

        #expect(AgentCommand.connect(on: .mac, of: agents).line.contains(folderOnAMac))
        #expect(AgentCommand.connect(on: .linux, of: agents).line.contains(kindOnLinux))
    }

    // MARK: An agent that is not reached

    nonisolated struct NotReached: Sendable, CustomTestStringConvertible {
        let what: String
        var system = MachineSystem.linux

        /// How the agent's program ends at once, or what the agent says to `hello`.
        var fails: (status: Int32, said: String)?
        var hello: CatalogReply? = PlayedAgent.hello()

        let kind: Trouble.Kind
        let isTriedAgain: Bool
        var said: String?

        var testDescription: String {
            what
        }
    }

    /// Each trouble of an agent's, from the machine's own words to what a screen is
    /// told: its kind at the stage of the agent, whether it is tried again by
    /// itself, and what the machine said.
    @Test(arguments: [
        NotReached(what: "no zutto-session on a Linux machine", fails: (127, "sh: zutto-session: not found\n"), kind: .agentMissing, isTriedAgain: false),
        NotReached(what: "one that cannot be run there", fails: (126, "zutto-session: not a program this machine can run\n"), kind: .agentMissing, isTriedAgain: false),
        NotReached(what: "no Zutto on a Mac", system: .mac, fails: (127, "zsh: no such file or directory\n"), kind: .agentMissing, isTriedAgain: false),
        NotReached(what: "a Mac whose agent does not run", system: .mac, fails: (69, ""), kind: .agentNotRunning, isTriedAgain: true),
        NotReached(what: "a zutto-session from before the agent", fails: (64, "usage: zutto-session\n"), kind: .agentTooOld, isTriedAgain: false),
        NotReached(what: "a Linux agent below the least build", hello: PlayedAgent.hello(agent: 9), kind: .agentTooOld, isTriedAgain: false),
        NotReached(what: "an older agent on a Linux machine", hello: PlayedAgent.hello(catalog: CatalogVersion(version: 2, minVersion: 2)), kind: .agentTooOld, isTriedAgain: false),
        NotReached(what: "an older agent on a Mac", system: .mac, hello: PlayedAgent.hello(catalog: CatalogVersion(version: 2, minVersion: 2)), kind: .agentTooOld, isTriedAgain: false),
        NotReached(what: "an agent that says no versions", system: .mac, hello: PlayedAgent.hello(catalog: nil), kind: .agentTooOld, isTriedAgain: false),
        NotReached(what: "a newer agent", hello: PlayedAgent.hello(catalog: CatalogVersion(version: 99, minVersion: 98)), kind: .thisAppTooOld, isTriedAgain: false),
        NotReached(what: "a link that failed otherwise", system: .mac, fails: (3, "it broke\n"), kind: .agentFailed, isTriedAgain: true, said: "it broke"),
    ])
    func anAgentThatIsNotReachedIsTheMachinesStanding(row: NotReached) async throws {
        agent.fails = row.fails
        agent.hello = row.hello

        let (store, machine) = try await loggedIn(.sample(system: row.system))
        let standing = Standing.troubled(Trouble(row.kind, said: row.said, isTriedAgain: row.isTriedAgain))

        #expect(await eventually { machine.standing == standing })
        #expect(Trouble(row.kind).stage == .agent)

        // The machine was reached: its link is there, and stands by until nothing rides it for a while.
        #expect(phase(of: machine, in: store) == .open)
        #expect(bench.ssh.asked.count == 1)

        // Tried again by itself, it waits; otherwise only the person has it tried.
        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.timing.waits.contains(.milliseconds(500)) == row.isTriedAgain)
        #expect(agent.lines.count == 1)

        // The person's try finds an agent that answers by now, on the link there is, which proves itself.
        agent.fails = nil
        agent.hello = PlayedAgent.hello()
        try #require(bench.ssh.links.last).willProve(true)
        store.tryAgain(machine.id)

        #expect(await eventually { machine.standing == .connected })
        #expect(agent.lines.count == 2)
        #expect(bench.ssh.asked.count == 1)
    }

    /// An agent that takes the connection and says nothing is waited for a while,
    /// and then tried again by itself. Until then the machine is being connected
    /// to, at the stage of the agent.
    @Test func anAgentThatSaysNothingIsSilentAndTriedAgain() async throws {
        bench.times.agentHello = .milliseconds(300)
        agent.hello = nil

        let (store, machine) = try await loggedIn()

        #expect(await eventually { machine.standing == .connecting(.agent) })
        #expect(await eventually(within: .seconds(20)) { machine.standing == .troubled(Trouble(.agentSilent, isTriedAgain: true)) })
        #expect(phase(of: machine, in: store) == .open)
        #expect(await eventually { bench.timing.waits.contains(.milliseconds(500)) })

        // It answers at the next try.
        agent.hello = PlayedAgent.hello()
        bench.timing.elapse(.milliseconds(500))

        #expect(await eventually { machine.standing == .connected })
        #expect(bench.ssh.asked.count == 1)
    }

    /// An agent that hands over to a newer one is updating, and followed again a
    /// moment later; one that keeps handing over is a trouble the person has tried.
    @Test func anAgentThatHandsOverIsUpdatingAndFollowedAgain() async throws {
        agent.agent.catalog = Self.catalog

        let (store, machine) = try await loggedIn()

        #expect(await eventually { machine.standing == .connected })

        agent.agent.end()

        #expect(await eventually { machine.standing == .updating })
        #expect(await eventually { bench.timing.waits.contains(.seconds(1)) })
        #expect(phase(of: machine, in: store) == .open)

        bench.timing.elapse(.seconds(1))

        #expect(await eventually { machine.standing == .connected })
        #expect(agent.lines.count == 2)

        // It subscribes from the revision it has, and keeps what it showed.
        let subscribed = try #require(agent.asked.last { $0.ask == CatalogRequest.subscribeWord })

        #expect(subscribed.since == 12)
        #expect(subscribed.catalogID == Self.catalog.id)

        // An agent that keeps handing over is followed three times in a row, and then no more by itself.
        let moments = { bench.timing.waits.count { $0 == .seconds(1) } }

        agent.fails = (CatalogReply.handingOverStatus, "")
        agent.agent.end()

        for handOver in 2...3 {
            #expect(await eventually { moments() == handOver }, "hand-over \(handOver)")
            #expect(machine.standing == .updating)

            bench.timing.elapse(.seconds(1))
        }

        #expect(await eventually { machine.standing == .troubled(Trouble(.agentFailed)) })
        #expect(agent.lines.count == 4)
        #expect(moments() == 3)
    }

    /// A machine whose SSH server takes no more programs on the link has the agent's
    /// follower told so, and is tried again.
    @Test func aMachineThatTakesNoMoreProgramsSaysSo() async throws {
        let (store, machine) = try await loggedIn()

        #expect(await eventually { machine.standing == .connected })

        let link = try #require(bench.ssh.links.last)

        agent.agent.end()

        #expect(await eventually { machine.standing == .updating })
        #expect(await eventually { bench.timing.waits.contains(.seconds(1)) })

        link.willRun(.trouble(.channelRefused))
        bench.timing.elapse(.seconds(1))

        #expect(await eventually { machine.standing == .troubled(Trouble(.tooManySessions, isTriedAgain: true)) })
        #expect(store.state.connections.records[machine.id]?.notRun == .channelRefused)
        #expect(!link.isClosed)
        #expect(await eventually { bench.timing.waits.last == .milliseconds(500) })

        bench.timing.elapse(.milliseconds(500))

        #expect(await eventually { machine.standing == .connected })
        #expect(bench.ssh.asked.count == 1)
    }

    // MARK: What is no trouble

    /// A machine that is held back while its agent's follower waits to try again:
    /// the try comes due, is told to stand by, and is no trouble. The tries are not
    /// counted on, the wait does not grow, what was asked of the agent is not given
    /// up, and nothing waits or asks until the hold ends: then the try is made,
    /// once.
    @Test func aTryThatComesDueWithinAHoldIsMadeWhenItEndsAndCountsForNothing() async throws {
        let (store, machine) = try await listed()

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })

        // A return a minute later asks again, and the machine does not finish that login in time.
        store.enteredBackground()
        bench.timing.elapse(.seconds(61))
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.trouble(.tooSlow))

        #expect(await eventually { followed(machine, in: store)?.phase == .reconnecting(.notReached("noAnswer")) })
        #expect(await eventually { bench.timing.waits.contains(.milliseconds(500)) })
        #expect(followed(machine, in: store)?.retries == 1)

        let waits = bench.timing.waits.count

        // The wait is over, well within the hold.
        bench.timing.elapse(.seconds(1))

        #expect(await eventually { store.state.connections.records[machine.id]?.owesATry == true })
        #expect(followed(machine, in: store)?.phase == .reconnecting(.notReached("noAnswer")))
        #expect(followed(machine, in: store)?.retries == 1)
        #expect(machine.standing == .troubled(Trouble(.noAnswer, at: .login, isTriedAgain: true)))

        // Nothing spins: no wait was asked for, and a change of the network asks no login either.
        bench.network.change()
        bench.timing.elapse(.seconds(57))

        try await Task.sleep(for: .milliseconds(30))

        #expect(bench.timing.waits.count == waits)
        #expect(bench.ssh.asked.count == 2)
        #expect(followed(machine, in: store)?.retries == 0)
        #expect(store.state.connections.records[machine.id]?.owesATry == true)

        // The minute is over.
        bench.timing.elapse(.seconds(2))

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(bench.ssh.asked.count == 3)
        #expect(store.state.connections.records[machine.id]?.owesATry == false)

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
    }

    // MARK: Leaving and coming back

    /// Where the engine is with following an agent when the app is left.
    nonisolated enum Following: String, Sendable, CaseIterable, CustomTestStringConvertible {
        case reaching, agentConnecting, connected, waitingToTryAgain, withoutZutto, refused

        var testDescription: String {
            rawValue
        }
    }

    /// Leaving in each phase of following an agent: the agent is let go of before
    /// the links close, as many links are closed as were opened within the time the
    /// leaving has, nothing waits or connects while the app is away, and the list
    /// keeps what it showed. The return asks each machine again, but one that waits
    /// for the person, and the machine is connected with the list it had.
    @Test(arguments: Following.allCases)
    func leavingAndReturningInEachPhaseOfFollowingAnAgent(following: Following) async throws {
        bench.times.agentHello = .seconds(30)
        agent.agent.catalog = Self.catalog

        let (store, machine) = try await listed()
        var logins = 1

        switch following {
        case .reaching:
            break

        case .agentConnecting:
            agent.hello = nil
            bench.ssh.answer(.loggedIn)

            #expect(await eventually { machine.standing == .connecting(.agent) })

        case .connected:
            bench.ssh.answer(.loggedIn)

            #expect(await eventually { machine.standing == .connected })

        case .waitingToTryAgain:
            bench.ssh.answer(.trouble(.noAnswer))

            #expect(await eventually { bench.timing.waits.contains(.milliseconds(500)) && bench.timing.waiting == 1 })

        case .withoutZutto:
            bench.agents.none(at: Self.host)
            bench.ssh.answer(.loggedIn)

            #expect(await eventually { machine.standing == .troubled(Trouble(.agentMissing)) })

        case .refused:
            bench.ssh.answer(.trouble(.loginRefused))

            #expect(await eventually { followed(machine, in: store)?.phase == .unreachable(.needsThePerson("loginRefused")) })
            #expect(machine.standing == .troubled(Trouble(.loginRefused)))
        }

        let shown = followed(machine, in: store)?.mirror
        let lines = agent.lines.count

        #expect((shown != nil) == (following == .connected))

        // Leaving.
        store.enteredBackground()

        #expect(store.agents.hasChannel(for: machine.id) == false)
        #expect(followed(machine, in: store)?.mirror == shown)
        #expect(followed(machine, in: store)?.isLeft == (following != .refused))

        // A try that is under way has the time of the leaving, and is cut then.
        if following == .reaching {
            #expect(await eventually { bench.timing.waits.contains(.seconds(2)) })

            bench.timing.elapse(.seconds(2))
        }

        #expect(await eventually { !bench.background.isHeld })
        #expect(bench.ssh.open == 0)
        #expect(bench.ssh.held == 0)
        #expect(bench.ssh.links.allSatisfy { $0.programs.allSatisfy(\.isOver) })
        #expect(bench.background.begun == 1 && bench.background.ended == 1)

        // Away, time passes and the network changes: nothing waits, connects or asks.
        bench.timing.elapse(.seconds(600))
        bench.network.change()

        try await Task.sleep(for: .milliseconds(30))

        #expect(bench.timing.waiting == 0)
        #expect(bench.ssh.asked.count == logins)
        #expect(agent.lines.count == lines)
        #expect(followed(machine, in: store)?.mirror == shown)

        // Back: a return twice is one return.
        agent.hello = PlayedAgent.hello()
        bench.agents.some(at: Self.host)
        store.becameActive()
        store.becameActive()

        // Every machine is being connected to: also the one that refused the login, more than a minute ago.
        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { bench.ssh.held == 1 })

        logins += 1

        #expect(bench.ssh.asked.count == logins)

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(agent.lines.count == lines + 1)
        #expect(bench.ssh.open == 1)

        // The list it had is the list it has: asked for from the revision it showed.
        let subscribed = try #require(agent.asked.last { $0.ask == CatalogRequest.subscribeWord })

        #expect(subscribed.since == (shown?.revision ?? 0))
        #expect(followed(machine, in: store)?.mirror == Self.catalog)
    }

    /// Active after inactive alone is no return: nothing is said to any agent, and
    /// nothing connects.
    @Test func activeAfterInactiveAloneSaysNothingToAnAgent() async throws {
        let (store, machine) = try await loggedIn()

        #expect(await eventually { machine.standing == .connected })

        let before = store.state.catalog
        let asked = agent.asked.count

        store.becameActive()
        store.becameActive()

        try await Task.sleep(for: .milliseconds(30))

        #expect(store.state.catalog == before)
        #expect(agent.lines.count == 1)
        #expect(agent.asked.count == asked)
        #expect(machine.standing == .connected)
    }

    /// A catalog a played agent keeps: a folder with a workspace in it, another
    /// workspace, and three sessions.
    nonisolated static let catalog = Catalog(
        id: "C0000000-0000-4000-8000-00000000000A",
        revision: 12,
        workspaces: [
            CatalogWorkspace(id: "W1", number: 1, name: "Work", folder: "F1"),
            CatalogWorkspace(id: "W2", number: 2),
        ],
        sessions: [
            CatalogSession(id: "S1", socket: "/tmp/zutto/S1", workspace: "W1", name: "build"),
            CatalogSession(id: "S2", socket: "/tmp/zutto/S2", workspace: "W1"),
            CatalogSession(id: "S3", socket: "/tmp/zutto/S3", workspace: "W2", directory: "/home/me"),
        ],
        folders: [CatalogFolder(id: "F1", name: "Infra")],
        order: ["F1", "W1", "W2"]
    )

    // MARK: A change of the network

    /// A change of the network in front: the agent that looks connected is asked at
    /// once whether it still is, beside the proof of its link.
    @Test func aChangeOfTheNetworkAsksAnAgentThatLooksConnected() async throws {
        let (store, machine) = try await loggedIn()

        #expect(await eventually { machine.standing == .connected })

        let link = try #require(bench.ssh.links.last)
        let pings = { agent.asked.count { $0.ask == CatalogRequest.pingWord } }

        #expect(pings() == 0)

        bench.network.change()
        link.prove(true)

        // The agent's follower looks every second or so: the next look asks.
        bench.timing.elapse(.milliseconds(1250))

        #expect(await eventually { pings() == 1 })
        #expect(machine.standing == .connected)
        #expect(store.machines == [machine])
    }

    // MARK: An answer that waits behind a terminal's output

    /// On a slow line the agent's answer comes behind what a program prints, long after it was
    /// asked for. While anything arrives the machine stays connected, also with a link that the
    /// agent's follower did not hear from; once nothing does, it is not connected as ever.
    @Test func aLateAnswerIsNoLostConnectionWhileTheMachineIsHeard() async throws {
        let (store, machine) = try await loggedIn()

        #expect(await eventually { machine.standing == .connected })

        let link = try #require(bench.ssh.links.last)
        let pings = { agent.asked.count { $0.ask == CatalogRequest.pingWord } }

        agent.agent.answersPings = false
        #expect(await eventually { bench.timing.waiting > 0 })
        bench.timing.elapse(.seconds(6))
        #expect(await eventually { pings() == 1 })

        for _ in 0..<12 {
            link.hears(at: bench.timing.now + .seconds(4))
            bench.timing.elapse(.seconds(4))
            try await Task.sleep(for: .milliseconds(20))

            #expect(machine.standing == .connected)
            #expect(link.proofs.isEmpty)
        }

        // Silence: the connection to the agent is given up, and the link has to prove itself.
        for _ in 0..<5 {
            bench.timing.elapse(.seconds(3))
            try await Task.sleep(for: .milliseconds(20))
        }

        #expect(await eventually { machine.standing != .connected })
        #expect(await eventually { !link.proofs.isEmpty })
        #expect(store.machines == [machine])
    }

    // MARK: Trying again

    /// A refresh tries every machine and returns once each has answered or failed.
    @Test func aRefreshReturnsOnceEveryMachineAnswered() async throws {
        let (store, machine) = try await loggedIn()

        #expect(await eventually { machine.standing == .connected })

        // A machine that is connected is asked whether it still is, and waited for until it said so.
        let link = try #require(bench.ssh.links.last)
        let hasProven = Flag()

        let proving = Task {
            await store.refresh()

            hasProven.value = true
        }

        #expect(await eventually { link.proofs.count == 1 })
        #expect(await eventually { bench.timing.waits.contains(ZuttoStore.refreshLimit) })
        #expect(!hasProven.value)
        #expect(machine.standing == .connected)

        link.prove(true)

        #expect(await eventually { hasProven.value })

        await proving.value

        // A machine whose agent is not reached is tried, and waited for.
        bench.agents.none(at: Self.host)
        agent.agent.end()

        #expect(await eventually { machine.standing == .updating })

        let isBack = Flag()

        link.willProve(true)

        let refreshing = Task {
            await store.refresh()

            isBack.value = true
        }

        #expect(await eventually { machine.standing == .troubled(Trouble(.agentMissing)) })
        #expect(await eventually { isBack.value })

        await refreshing.value
    }

    private final class Flag {
        var value = false
    }

    /// While the app is not in front nothing is asked of a machine, and a refresh
    /// has nothing to wait for: it returns at once.
    @Test func aRefreshWhileTheAppIsAwayReturnsAtOnce() async throws {
        let (store, machine) = try await loggedIn()

        #expect(await eventually { machine.standing == .connected })

        store.enteredBackground()

        #expect(await eventually { !bench.background.isHeld })

        await store.refresh()

        #expect(!bench.timing.waits.contains(ZuttoStore.refreshLimit))
        #expect(bench.ssh.asked.count == 1)

        // And one that waits when the app is left is let go.
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        let isBack = Flag()

        let refreshing = Task {
            await store.refresh()

            isBack.value = true
        }

        #expect(await eventually { bench.timing.waits.contains(ZuttoStore.refreshLimit) })
        #expect(!isBack.value)

        store.enteredBackground()

        #expect(await eventually { isBack.value })

        await refreshing.value
    }

    // MARK: A machine that is another now

    /// A machine is saved at another host while what its agent told last is still
    /// on its way to the store: none of it is taken for the machine as it is now,
    /// whose agent has told nothing yet. Wherever on its way it is: the test lets it
    /// go so many turns of the main actor far.
    @Test(arguments: 0...12)
    func whatAMachineToldAtItsOldHostIsNotTakenForTheNewOne(turns: Int) async throws {
        let (store, machine) = try await loggedIn()

        #expect(await eventually { machine.standing == .connected })

        let before = try #require(followed(machine, in: store)?.mirror)
        let workspace = CatalogWorkspace(id: UUID().uuidString, number: 1, name: "of the old host")

        agent.agent.happen(.snapshot(Catalog(id: before.id, revision: before.revision + 5, workspaces: [workspace])))

        for _ in 0..<turns {
            await Task.yield()
        }

        guard followed(machine, in: store)?.mirror == before else {
            return
        }

        _ = store.change(machine.id, to: .sample(host: "elsewhere.example"))
        #expect(followed(machine, in: store)?.mirror == nil)

        // Whatever was on its way has arrived by the time the new host is asked for a login.
        #expect(await eventually { bench.ssh.held == 1 })

        try await Task.sleep(for: .milliseconds(50))

        #expect(followed(machine, in: store)?.mirror == nil)
        #expect(machine.standing == .connecting(.reaching))
    }

    /// The app is left and returned to while the first try is still reaching the
    /// machine: the two wait for one link, and the agent's program is run on it once.
    @Test func aReturnWhileTheFirstTryIsUnderWayRunsTheAgentsProgramOnce() async throws {
        let (store, machine) = try await listed()

        store.enteredBackground()
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })

        try await Task.sleep(for: .milliseconds(50))

        #expect(agent.lines.count == 1)
        #expect(bench.ssh.links.last?.programs.count == 1)
        #expect(machine.standing == .connected)
    }

    /// A machine that does not answer keeps a refresh for a few seconds at most, and
    /// the try goes on; and a refresh whose task is cancelled returns at once.
    @Test func aRefreshWaitsAFewSecondsAtMostAndEndsWhenItIsCancelled() async throws {
        let (store, machine) = try await listed()

        let isBack = Flag()

        let refreshing = Task {
            await store.refresh()

            isBack.value = true
        }

        #expect(await eventually { bench.timing.waits.contains(ZuttoStore.refreshLimit) })

        try await Task.sleep(for: .milliseconds(30))

        #expect(!isBack.value)

        bench.timing.elapse(ZuttoStore.refreshLimit)

        #expect(await eventually { isBack.value })
        #expect(machine.standing == .connecting(.reaching))
        #expect(bench.ssh.held == 1)

        await refreshing.value

        let cancelled = Task {
            await store.refresh()
        }

        try await Task.sleep(for: .milliseconds(30))

        cancelled.cancel()

        await cancelled.value

        #expect(bench.ssh.held == 1)
        #expect(bench.ssh.asked.count == 1)
    }
}

extension FakeSSHProgram {
    /// Whether the program was closed from this side or ended.
    var isOver: Bool {
        isClosed || hasEnded
    }
}
