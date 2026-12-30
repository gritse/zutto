//
//  StoreTabTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// The open tab through the store, as a screen and the terminal's library use it:
/// on a played machine whose Zutto the shared library plays, with the terminal's
/// library and each attach's client played too. These are the seams: what lets a
/// tab go, leaving in each phase of an attach, what an attach that was let go of
/// still says, a tab that changes on its machine while it is open here, and typing.
@MainActor
@Suite(.timeLimit(.minutes(2)))
struct StoreTabTests {
    private let bench = Bench()

    /// Holds the store of a test that looks at its terminal alone: a terminal holds
    /// its store weakly, as an app's one store lives as long as the app.
    private final class Kept {
        var store: ZuttoStore?
    }

    private let kept = Kept()

    private static let host = "workshop.example"
    private static let workspace = "00000000-0000-4000-8000-0000000000B1"
    private static let first = "00000000-0000-4000-8000-0000000000A1"
    private static let second = "00000000-0000-4000-8000-0000000000A2"

    private static let catalog = Catalog(
        id: "C0000000-0000-4000-8000-00000000000B",
        revision: 7,
        workspaces: [CatalogWorkspace(id: workspace, number: 1, name: "Work")],
        sessions: [
            CatalogSession(id: first, socket: "/tmp/zutto/first", workspace: workspace),
            CatalogSession(id: second, socket: "/tmp/zutto/second", workspace: workspace),
        ]
    )

    private var agent: PlayedAgent {
        bench.agents[Self.host]
    }

    /// A store with the app in front and one machine that is connected, and the ids
    /// of its two tabs.
    private func connected() async throws -> (store: ZuttoStore, machine: Machine, tabs: [WorkspaceTab.ID]) {
        agent.agent.catalog = Self.catalog

        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))

        kept.store = store

        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)

        let machine = try #require(store.machine(id))

        #expect(await eventually { machine.standing == .connected })

        return (store, machine, [Self.first, Self.second].map { WorkspaceTab.ID(machine: id, session: $0) })
    }

    /// The shell and the client of an attach, by its number.
    private func attach(_ number: Int) throws -> (shell: FakeTabShell, client: FakeTabClient) {
        (try #require(bench.terminals.shell(ofAttach: number)), try #require(bench.tabClients.clients[number]))
    }

    /// A tab that is open in surface 1 and attached, painted.
    private func opened() async throws -> (store: ZuttoStore, machine: Machine, terminal: TabTerminal, tabs: [WorkspaceTab.ID]) {
        let (store, machine, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        terminal.appeared(in: 1, shownBy: bench.terminals)
        try attach(1).shell.onPainted()

        #expect(terminal.cover == nil)
        #expect(terminal.takesInput)

        return (store, machine, terminal, tabs)
    }

    /// Leaves the app and comes back to it, with the machine connected again.
    private func leaveAndReturn(_ store: ZuttoStore, _ machine: Machine, meanwhile: () -> Void = {}) async {
        store.enteredBackground()
        #expect(await eventually { bench.ssh.open == 0 })
        meanwhile()
        store.becameActive()
        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)
        #expect(await eventually { machine.standing == .connected })
    }

    /// The agent says that the first session ended, or that it runs again.
    private func sessionEnds(_ reason: CatalogEndReason, revision: Int = 8) {
        var ended = Self.catalog.sessions[0]

        ended.state = .ended
        ended.endReason = reason
        agent.agent.catalog?.sessions[0] = ended
        agent.agent.catalog?.revision = revision
        agent.agent.happen(.session(CatalogEvent.sessionEndedWord, ended, revision: revision))
    }

    private func sessionRunsAgain(revision: Int = 9) {
        let running = Self.catalog.sessions[0]

        agent.agent.catalog?.sessions[0] = running
        agent.agent.catalog?.revision = revision
        agent.agent.happen(.session(CatalogEvent.sessionRestartedWord, running, revision: revision))
    }

    /// Lets what is under way come to rest, where a test says that nothing follows.
    private func settle() async {
        try? await Task.sleep(for: .milliseconds(80))
    }

    /// The attaches whose clients were not closed.
    private var connected: [Int] {
        bench.tabClients.clients.filter { !$0.value.isClosed }.keys.sorted()
    }

    /// The session of an attach prints, and its view shows it.
    private func prints(_ number: Int) throws {
        try attach(number).shell.session.giveBack(1)
    }

    // MARK: What opens a tab, and lets it go

    @Test func askingForATerminalConnectsNothingAndHandsOutOneObject() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        #expect(store.terminal(for: tabs[0]) === terminal)
        #expect(store.terminal(for: tabs[1]) !== terminal)
        #expect(terminal.cover == .opening(isSlow: false))
        #expect(!terminal.hasPicture)
        #expect(!terminal.takesInput)
        #expect(bench.tabClients.attaches.isEmpty)
        #expect(store.state.tab == TabState())
    }

    @Test func aSurfaceInSightAttachesItsTabWithoutTakingItFromAnotherZutto() async throws {
        let (store, machine, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        terminal.appeared(in: 1, shownBy: bench.terminals)

        let zutto = try #require(store.state.zutto)

        #expect(bench.tabClients.attaches == [
            TabAttach(number: 1, tab: tabs[0], socket: "/tmp/zutto/first", system: .linux, zutto: zutto, takingBack: false, surface: 1),
        ])

        let (shell, client) = try attach(1)

        #expect(shell.calls == [.attach(surface: 1)])
        #expect(client.calls.isEmpty)
        #expect(terminal.cover == .opening(isSlow: false))
        #expect(!terminal.takesInput)

        shell.onPainted()

        #expect(shell.calls == [.attach(surface: 1), .place(surface: 1)])
        #expect(terminal.cover == nil)
        #expect(terminal.hasPicture)
        #expect(terminal.takesInput)
        #expect(machine.standing == .connected)

        // A surface that did appear again, as after a swipe back that was not finished, attaches nothing.
        terminal.appeared(in: 1, shownBy: bench.terminals)

        #expect(bench.tabClients.attaches.count == 1)
    }

    @Test func aSurfaceThatGoesLetsItsTabGoATurnLater() async throws {
        let (store, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        terminal.disappeared(from: 1)

        #expect(!client.isClosed)
        #expect(await eventually { client.isClosed })
        #expect(shell.calls.suffix(2) == [.letGo, .discard])
        #expect(store.state.tab == { var tab = TabState(); tab.attaches = 1; return tab }())
        #expect(terminal.cover == .opening(isSlow: false))
        #expect(!terminal.hasPicture)
        #expect(!terminal.takesInput)
        #expect(connected.isEmpty)
        #expect(bench.tabClients.forgotten == [1])
    }

    /// One surface pushed over another for the same tab, and popped again: the tab
    /// keeps its one client, and the view moves.
    @Test func twoSurfacesForOneTabShareOneAttach() async throws {
        let (store, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        terminal.disappeared(from: 1)
        terminal.appeared(in: 2, shownBy: bench.terminals)
        await Task.yield()
        await Task.yield()

        #expect(await eventually { store.state.tab.surfaces == [TabSurface(id: 2, tab: terminal.id)] })
        #expect(!client.isClosed)
        #expect(bench.tabClients.attaches.count == 1)
        #expect(shell.calls == [.attach(surface: 1), .place(surface: 1), .place(surface: 2)])
        #expect(terminal.cover == nil)

        terminal.disappeared(from: 2)
        terminal.appeared(in: 1, shownBy: bench.terminals)
        try? await Task.sleep(for: .milliseconds(20))

        #expect(!client.isClosed)
        #expect(bench.tabClients.attaches.count == 1)
        #expect(shell.calls.last == .place(surface: 1))
    }

    @Test func anotherTabInTheSameSurfaceLetsTheOldOneGoAndAttachesTheNew() async throws {
        let (store, _, terminal, tabs) = try await opened()
        let old = try attach(1)
        let next = store.terminal(for: tabs[1])

        next.took(over: 1)

        #expect(old.client.isClosed)
        #expect(old.shell.calls.suffix(2) == [.letGo, .discard])
        #expect(bench.tabClients.attaches.map(\.tab) == tabs)
        #expect(bench.tabClients.attaches.last?.socket == "/tmp/zutto/second")
        #expect(terminal.cover == .opening(isSlow: false))
        #expect(!terminal.hasPicture)
        #expect(next.cover == .opening(isSlow: false))

        try attach(2).shell.onPainted()

        #expect(next.cover == nil)
        #expect(connected == [2])
    }

    /// Six quick changes of tabs leave one client, the last tab's.
    @Test func quickChangesOfTabsLeaveOneAttach() async throws {
        let (store, _, tabs) = try await connected()
        let terminals = tabs.map { store.terminal(for: $0) }

        terminals[0].appeared(in: 1, shownBy: bench.terminals)

        for change in 1...6 {
            terminals[change % 2].took(over: 1)
        }

        #expect(bench.tabClients.attaches.count == 7)
        #expect(connected == [7])
        #expect(bench.tabClients.clients.filter { !$0.value.isClosed }.keys.sorted() == [7])
        #expect(bench.tabClients.attaches.last?.tab == tabs[0])
    }

    // MARK: Leaving and returning

    /// Leaving tells the session close before the agents are let go of and the
    /// links close, as the reducer orders its effects.
    @Test func leavingClosesTheSessionBeforeTheLinks() async throws {
        let (store, machine, _, _) = try await opened()

        var state = store.state
        let effects = mobileReduce(state: &state, action: .enteredBackground)

        #expect(effects == [
            .presence(.holdBackgroundTime),
            .connections(.away),
            .tab(.letGo(attach: 1)),
            .catalog(.disconnect(machine.id.catalog)),
            .connections(.closeLinks),
            .push(.count(PushNumbers())),
            .tab(.takeInput(attach: nil)),
        ])
    }

    @Test func leavingWithAnAttachedTabKeepsThePictureAndRefusesTyping() async throws {
        let (store, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        store.enteredBackground()

        #expect(client.calls == [.close])
        #expect(shell.calls == [.attach(surface: 1), .place(surface: 1), .letGo])
        #expect(terminal.cover == .reconnecting(nil))
        #expect(terminal.hasPicture)
        #expect(!terminal.takesInput)
        #expect(store.state.tab.open?.attachment.phase == .reconnecting(hasView: true))

        // The view that is still on screen has the keyboard: what is typed is refused and counted.
        shell.typeOnTheKeyboard("ls\r")

        #expect(!terminal.press(.enter))
        #expect(terminal.refusedInputs == 2)
        #expect(client.written.isEmpty)
    }

    /// Back: a fresh view with a client and a number of its own, once the machine
    /// answered; the old picture goes when the fresh one is painted.
    @Test func returningAttachesAFreshViewOnceTheMachineAnswered() async throws {
        let (store, machine, terminal, tabs) = try await opened()
        let old = try attach(1)

        store.enteredBackground()
        #expect(await eventually { bench.ssh.open == 0 })

        store.becameActive()

        #expect(terminal.cover == .reconnecting(nil))
        #expect(bench.tabClients.attaches.count == 1)
        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(bench.tabClients.attaches.count == 2)
        #expect(bench.tabClients.attaches[1] == TabAttach(
            number: 2, tab: tabs[0], socket: "/tmp/zutto/first", system: .linux, zutto: store.state.zutto ?? "", takingBack: false, surface: 1
        ))

        let fresh = try attach(2)

        #expect(fresh.shell !== old.shell)
        #expect(terminal.cover == .opening(isSlow: false))
        #expect(terminal.hasPicture)
        #expect(!old.shell.calls.contains(.discard))

        // Typing is refused until the fresh view is painted, and nothing is kept.
        #expect(!terminal.type("x"))

        fresh.shell.onPainted()

        #expect(old.shell.calls.last == .discard)
        #expect(fresh.shell.calls == [.attach(surface: 1), .place(surface: 1)])
        #expect(terminal.cover == nil)
        #expect(terminal.type("y"))
        #expect(fresh.client.written == "y")
        #expect(old.client.written.isEmpty)
    }

    @Test func leavingWhileATabAttachesGivesTheAttachUpAndTheReturnAttachesAnew() async throws {
        let (store, machine, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        terminal.appeared(in: 1, shownBy: bench.terminals)

        let first = try attach(1)

        store.enteredBackground()

        #expect(first.client.calls == [.close])
        #expect(first.shell.calls == [.attach(surface: 1), .letGo, .discard])
        #expect(store.state.tab.open?.attachment.phase == .unattached)
        #expect(terminal.cover == .reconnecting(nil))
        #expect(!terminal.hasPicture)

        // A paint that comes while the app is left is the one of an attach that was let go of.
        first.shell.onPainted()

        #expect(store.state.tab.open?.attachment.phase == .unattached)
        #expect(!terminal.hasPicture)
        #expect(first.shell.calls == [.attach(surface: 1), .letGo, .discard])

        #expect(await eventually { bench.ssh.open == 0 })
        store.becameActive()
        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(bench.tabClients.attaches.map(\.number) == [1, 2])
    }

    /// The end of a connection that was let go of comes late, and is not taken for
    /// the end of the connection the tab has by then.
    @Test func theLateEndOfAnAttachThatWasLetGoOfChangesNothing() async throws {
        let (store, machine, terminal, _) = try await opened()
        let old = try attach(1)

        store.enteredBackground()
        #expect(await eventually { bench.ssh.open == 0 })
        store.becameActive()
        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)
        #expect(await eventually { machine.standing == .connected })

        try attach(2).shell.onPainted()

        let before = store.state

        old.client.lose(.connectionLost)
        old.shell.onLost()
        old.shell.onPainted()

        #expect(store.state == before)
        #expect(terminal.cover == nil)
        #expect(terminal.takesInput)
    }

    @Test func aReturnThatFindsTheTabTakenSaysSoAndTakesNothing() async throws {
        let (store, machine, terminal, _) = try await opened()

        store.enteredBackground()
        #expect(await eventually { bench.ssh.open == 0 })
        store.becameActive()

        // Another Zutto shows it meanwhile, as its machine says before the tab is back.
        store.send(.catalog(.told(machine.id.catalog, .status([:], windows: [Self.first: "another Zutto"]))))

        #expect(terminal.cover == .shownElsewhere)

        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(terminal.cover == .shownElsewhere)
        #expect(bench.tabClients.attaches.count == 1)

        terminal.showHere()

        #expect(bench.tabClients.attaches.count == 2)
        #expect(bench.tabClients.attaches.last?.takingBack == true)
    }

    // MARK: Taken, ended, gone

    @Test func aTabAnotherZuttoTakesIsTakenBackOnlyByThePerson() async throws {
        let (store, _, terminal, _) = try await opened()
        let first = try attach(1)

        first.client.lose(.replaced)
        first.shell.onLost()

        #expect(terminal.cover == .shownElsewhere)
        #expect(!terminal.takesInput)
        #expect(terminal.hasPicture)

        // Nothing attaches by itself: not a try, not the wait, not being shown again.
        terminal.tryAgain()
        terminal.appeared(in: 1, shownBy: bench.terminals)
        store.send(.tab(.attachDue(terminal.id)))

        #expect(bench.tabClients.attaches.count == 1)

        terminal.showHere()

        #expect(bench.tabClients.attaches.map(\.takingBack) == [false, true])
        #expect(first.client.isClosed)

        try attach(2).shell.onPainted()

        #expect(terminal.cover == nil)
        #expect(terminal.takesInput)
    }

    /// The agent says who shows a tab before anybody opens it: a tab that is another
    /// Zutto's says so at once, not only once its session refused.
    @Test func aTabItsMachineSaysIsShownElsewhereSaysSoBeforeItsSessionAnswers() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        agent.agent.happen(.status([:], windows: [Self.first: "another Zutto"]))

        #expect(await eventually { terminal.cover == .shownElsewhere })
        #expect(store.terminal(for: tabs[1]).cover == .opening(isSlow: false))

        // The session is asked all the same, and takes nothing.
        terminal.appeared(in: 1, shownBy: bench.terminals)

        #expect(terminal.cover == .shownElsewhere)
        #expect(bench.tabClients.attaches.map(\.takingBack) == [false])

        try attach(1).client.lose(.replaced)
        try attach(1).shell.onLost()

        #expect(terminal.cover == .shownElsewhere)
        #expect(bench.tabClients.attaches.count == 1)
    }

    /// What the agent said last can be some seconds old.
    @Test func aSessionThatIsFreeAfterAllIsShown() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        agent.agent.happen(.status([:], windows: [Self.first: "another Zutto"]))
        #expect(await eventually { terminal.cover == .shownElsewhere })

        terminal.appeared(in: 1, shownBy: bench.terminals)
        try attach(1).shell.onPainted()

        #expect(terminal.cover == nil)
        #expect(terminal.takesInput)
    }

    /// The button is there before the session refused, and does not wait for that.
    @Test func aTabIsTakenBackBeforeItsSessionAnswered() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        agent.agent.happen(.status([:], windows: [Self.first: "another Zutto"]))
        #expect(await eventually { terminal.cover == .shownElsewhere })

        terminal.appeared(in: 1, shownBy: bench.terminals)
        terminal.showHere()

        #expect(bench.tabClients.attaches.map(\.takingBack) == [false, true])
        #expect(try attach(1).client.isClosed)

        // The agent has not said yet that the other window went.
        #expect(terminal.cover == .opening(isSlow: false))

        try attach(2).shell.onPainted()

        #expect(terminal.cover == nil)
    }

    @Test func aTabThisZuttoShowsOrNobodyIsNotShownElsewhere() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])
        let own = try #require(store.state.zutto)

        agent.agent.happen(.status([:], windows: [Self.first: "another Zutto"]))
        #expect(await eventually { terminal.cover == .shownElsewhere })

        agent.agent.happen(.status([:], windows: [Self.first: own]))
        #expect(await eventually { terminal.cover == .opening(isSlow: false) })

        agent.agent.happen(.status([:], windows: [Self.first: "another Zutto"]))
        #expect(await eventually { terminal.cover == .shownElsewhere })

        agent.agent.happen(.status([:], windows: [Self.first: ""]))
        #expect(await eventually { terminal.cover == .opening(isSlow: false) })
    }

    @Test func aTakenTabThatNoWindowShowsAnyMoreAttachesAgainAndTakesNothing() async throws {
        let (_, _, terminal, _) = try await opened()
        let first = try attach(1)

        first.client.lose(.replaced)
        first.shell.onLost()
        #expect(terminal.cover == .shownElsewhere)

        agent.agent.happen(.status([:], windows: [Self.first: ""]))

        #expect(await eventually { bench.tabClients.attaches.count == 2 })
        #expect(bench.tabClients.attaches.last?.takingBack == false)
    }

    @Test func aSessionThatEndsIsCoveredAsEndedAndStartedAgainOnThePersonsWord() async throws {
        let (store, _, terminal, _) = try await opened()
        let first = try attach(1)
        var ended = Self.catalog.sessions[0]

        ended.state = .ended
        ended.endReason = .lost
        agent.agent.catalog?.sessions[0] = ended
        agent.agent.catalog?.revision = 8
        agent.agent.happen(.session(CatalogEvent.sessionEndedWord, ended, revision: 8))

        #expect(await eventually { terminal.cover == .ended(.lost) })

        first.client.lose(.sessionEnded)
        first.shell.onLost()

        #expect(terminal.cover == .ended(.lost))
        #expect(!terminal.takesInput)
        #expect(bench.tabClients.attaches.count == 1)

        // It stays so, whatever is tried, until the person starts it again.
        terminal.tryAgain()
        #expect(bench.tabClients.attaches.count == 1)

        terminal.startAgain()

        #expect(await eventually { agent.asked.last?.ask == CatalogRequest.restartWord })
        #expect(agent.asked.last?.session == Self.first)
        #expect(await eventually { bench.tabClients.attaches.count == 2 })
        #expect(store.tab(terminal.id)?.phase == .running)

        try attach(2).shell.onPainted()

        #expect(terminal.cover == nil)
    }

    /// The agent says that the session ended before the tab's own connection
    /// noticed, and the person taps Start Again at once: the ended session's attach
    /// is let go of, the tab attaches to the session that runs again, and what the
    /// old attach says later changes nothing.
    @Test func startingAgainBeforeTheOldAttachNoticedAttachesToTheNewSession() async throws {
        let (store, _, terminal, _) = try await opened()
        let first = try attach(1)

        sessionEnds(.lost)

        #expect(await eventually { terminal.cover == .ended(.lost) })
        #expect(!terminal.takesInput)
        #expect(!terminal.type("x"))

        terminal.startAgain()

        #expect(first.client.isClosed)
        #expect(await eventually { agent.asked.last?.ask == CatalogRequest.restartWord })
        #expect(await eventually { bench.tabClients.attaches.count == 2 })
        #expect(store.tab(terminal.id)?.phase == .running)

        // The old attach's end arrives now.
        first.client.lose(.sessionEnded)
        first.shell.onLost()
        await settle()

        #expect(bench.tabClients.attaches.count == 2)
        #expect(terminal.cover == .opening(isSlow: false))

        try attach(2).shell.onPainted()

        #expect(terminal.cover == nil)
        #expect(terminal.type("y"))
        #expect(try attach(2).client.written == "y")
        #expect(first.client.written.isEmpty)
    }

    /// Another Zutto, or the agent, starts the session again before the tab's own
    /// connection noticed that it had ended: the tab attaches to the session that
    /// runs, by itself, and does not end under "ended" over it.
    @Test func aSessionStartedAgainByAnotherBeforeTheOldAttachNoticedIsAttachedAnew() async throws {
        let (store, _, terminal, _) = try await opened()
        let first = try attach(1)

        sessionEnds(.renewing)
        #expect(await eventually { store.tab(terminal.id)?.phase != .running })

        sessionRunsAgain()
        #expect(await eventually { bench.tabClients.attaches.count == 2 })
        #expect(first.client.isClosed)
        #expect(terminal.hasPicture)

        first.client.lose(.sessionEnded)
        first.shell.onLost()
        await settle()

        #expect(bench.tabClients.attaches.count == 2)

        try attach(2).shell.onPainted()

        #expect(terminal.cover == nil)
        #expect(connected == [2])
    }

    /// The session ended and runs again, and the tab's own attach to the ended one
    /// was lost in between: it waits to be shown, which is at once.
    @Test func aSessionStartedAgainByAnotherAfterTheOldAttachWasLostIsAttachedAnew() async throws {
        let (_, _, terminal, _) = try await opened()
        let first = try attach(1)

        sessionEnds(.renewing)
        #expect(await eventually { terminal.cover == .ended(.renewing) })

        first.client.lose(.sessionEnded)
        first.shell.onLost()

        sessionRunsAgain()
        #expect(await eventually { bench.tabClients.attaches.count == 2 })

        try attach(2).shell.onPainted()

        #expect(terminal.cover == nil)
    }

    /// The shell ended under the tab, and the agent has not said yet what became of
    /// the session: it says that it runs. Start Again on that cover attaches anew.
    @Test func startingAgainAfterTheShellEndedAttachesWhileTheMachineSaysTheSessionRuns() async throws {
        let (_, _, terminal, _) = try await opened()
        let first = try attach(1)
        let asked = agent.asked.count

        first.shell.onShellEnded()

        #expect(terminal.cover == .ended(.unknown))
        #expect(!terminal.takesInput)
        #expect(bench.tabClients.attaches.count == 1)

        terminal.startAgain()

        #expect(bench.tabClients.attaches.count == 2)
        #expect(agent.asked.count == asked)
        #expect(terminal.cover == .opening(isSlow: false))

        // The session did end: the new attach says so, and the tab is ended again.
        try attach(2).client.lose(.sessionEnded)
        try attach(2).shell.onLost()

        #expect(terminal.cover == .ended(.unknown))
        #expect(bench.tabClients.attaches.count == 2)
    }

    @Test func aStartTheAgentRefusesLeavesTheTabEnded() async throws {
        let (_, _, terminal, _) = try await opened()
        var ended = Self.catalog.sessions[0]

        ended.state = .ended
        ended.endReason = .asked
        agent.agent.catalog?.sessions[0] = ended
        agent.agent.catalog?.revision = 8
        agent.agent.happen(.session(CatalogEvent.sessionEndedWord, ended, revision: 8))
        #expect(await eventually { terminal.cover == .ended(.asked) })

        // The agent says no: the session is not in its catalog any more.
        agent.agent.catalog?.sessions.remove(at: 0)
        terminal.startAgain()

        #expect(await eventually { agent.asked.last?.ask == CatalogRequest.subscribeWord })
        #expect(await eventually { terminal.cover == .gone })
        #expect(bench.tabClients.attaches.count == 1)
    }

    /// A tab that is closed on its machine while it is open here.
    @Test func aTabClosedOnItsMachineIsGoneAndLetsGo() async throws {
        let (store, _, terminal, _) = try await opened()
        let first = try attach(1)
        let closed = Self.catalog.sessions[0]

        agent.agent.catalog?.sessions.remove(at: 0)
        agent.agent.catalog?.revision = 8
        agent.agent.happen(.session(CatalogEvent.sessionClosedWord, closed, revision: 8))

        #expect(await eventually { terminal.cover == .gone })
        #expect(first.client.isClosed)
        #expect(store.tab(terminal.id) == nil)
        #expect(!terminal.takesInput)
        #expect(!terminal.press(.enter))

        // Its surface is still in sight, and nothing attaches for it.
        terminal.appeared(in: 1, shownBy: bench.terminals)
        terminal.tryAgain()

        #expect(bench.tabClients.attaches.count == 1)
    }

    @Test func aMachineThatIsRemovedTakesItsOpenTabAlong() async throws {
        let (store, machine, terminal, _) = try await opened()
        let first = try attach(1)

        store.remove(machine.id)

        #expect(terminal.cover == .gone)
        #expect(first.client.isClosed)
    }

    // MARK: A connection that goes

    @Test func aConnectionThatEndsUnderAnAttachedTabIsTakenUpAgain() async throws {
        let (_, _, terminal, _) = try await opened()
        let first = try attach(1)

        #expect(terminal.type("a"))

        first.client.lose(.connectionLost)
        first.shell.onLost()

        #expect(terminal.cover == .reconnecting(nil))
        #expect(terminal.hasPicture)
        #expect(!terminal.takesInput)
        #expect(terminal.doubtfulInput == .keys)
        #expect(await eventually { bench.timing.waits.contains(.milliseconds(250)) })

        bench.timing.elapse(.milliseconds(250))

        #expect(await eventually { bench.tabClients.attaches.count == 2 })
        #expect(first.client.isClosed)

        try attach(2).shell.onPainted()

        #expect(terminal.cover == nil)

        // What was in doubt stays until the screen dealt with it, and no other value is taken.
        #expect(terminal.doubtfulInput == .keys)
        terminal.doubtfulInput = nil
        #expect(terminal.doubtfulInput == nil)
    }

    @Test func aSessionThatDoesNotAnswerTwiceIsAFailureThePersonCanTryAgain() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        terminal.appeared(in: 1, shownBy: bench.terminals)

        for number in 1...2 {
            let (shell, client) = try attach(number)

            client.lose(.noAnswer)
            shell.onLost()

            if number == 1 {
                #expect(terminal.cover == .opening(isSlow: false))
                #expect(await eventually { bench.timing.waiting > 0 && bench.timing.waits.contains(.milliseconds(250)) })
                bench.timing.elapse(.milliseconds(250))
                #expect(await eventually { bench.tabClients.attaches.count == 2 })
            }
        }

        #expect(terminal.cover == .failed(TerminalFailure(.noAnswer)))
        #expect(bench.tabClients.attaches.count == 2)

        terminal.tryAgain()

        #expect(bench.tabClients.attaches.count == 3)
        #expect(terminal.cover == .opening(isSlow: false))
    }

    @Test func anOpeningThatTakesLongIsSlowAndTryingAgainAttachesAnew() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        terminal.appeared(in: 1, shownBy: bench.terminals)

        #expect(await eventually { bench.timing.waits.contains(.seconds(15)) })
        bench.timing.elapse(.seconds(15))

        #expect(await eventually { terminal.cover == .opening(isSlow: true) })

        let first = try attach(1)

        terminal.tryAgain()

        #expect(first.client.isClosed)
        #expect(bench.tabClients.attaches.count == 2)
        #expect(terminal.cover == .opening(isSlow: false))

        try attach(2).shell.onPainted()
        bench.timing.elapse(.seconds(15))
        try? await Task.sleep(for: .milliseconds(20))

        #expect(terminal.cover == nil)
    }

    // MARK: Typing

    /// Every key and text arrives once, in the order it was typed, whichever way it
    /// came; or it is refused and counted, and never arrives later.
    @Test func whatIsTypedArrivesOnceAndInOrderOrIsRefusedAndCounted() async throws {
        let (store, machine, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.press(.character("l")))
        shell.typeOnTheKeyboard("s")
        #expect(terminal.type(" -l"))
        #expect(terminal.press(.enter))
        #expect(terminal.send("echo done"))

        let typed = "<character(\"l\")>s -l<enter>echo done<enter>"

        #expect(client.written == typed)
        #expect(shell.calls.suffix(5) == [.press(.character("l"), []), .type(" -l"), .press(.enter, []), .paste("echo done"), .press(.enter, [])])
        #expect(terminal.refusedInputs == 0)

        // The machine's link is in doubt: nothing is covered, and nothing typed is taken.
        let link = try #require(bench.ssh.links.last)
        let asker = try #require(store.connections.asker(for: machine.id))

        _ = await asker.whenOpen()
        asker.doubt()

        #expect(await eventually { !terminal.takesInput })
        #expect(terminal.cover == nil)

        #expect(!terminal.press(.character("x")))
        #expect(!terminal.type("y"))
        #expect(!terminal.send("a message"))
        shell.typeOnTheKeyboard("z")

        #expect(terminal.refusedInputs == 4)
        #expect(client.written == typed)
        #expect(!shell.calls.contains(.paste("a message")))

        // Proven, it takes typing again, and nothing of what was refused arrives.
        link.prove(true)

        #expect(await eventually { terminal.takesInput })
        #expect(terminal.type("!"))
        #expect(client.written == typed + "!")
        #expect(terminal.refusedInputs == 4)
    }

    /// The person has turned to another tab, and the screen is on its way there: the tab they left is still open here,
    /// and its view has the keyboard. No key reaches it, by whichever way; what is no key goes on.
    @Test func noKeyReachesATabThatIsLeftForAnother() async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.type("ls"))

        terminal.refuseKeys(true)

        #expect(!terminal.press(.character("x")))
        #expect(!terminal.type("y"))
        shell.typeOnTheKeyboard("z")

        #expect(terminal.refusedInputs == 3)
        #expect(client.written == "ls")

        // Nothing is wrong with the tab: no button turns grey for that moment.
        #expect(terminal.takesInput)
        #expect(terminal.cover == nil)

        // What the terminal answers a program, and a message with its Return.
        shell.session.answer(Array("!".utf8)[...])
        #expect(terminal.send("a message"))
        #expect(client.written == "ls!a message<enter>")
        #expect(terminal.refusedInputs == 3)

        // It is the one that is shown after all.
        terminal.refuseKeys(false)

        #expect(terminal.press(.escape))
        shell.typeOnTheKeyboard("q")
        #expect(client.written == "ls!a message<enter><escape>q")
        #expect(terminal.refusedInputs == 3)
    }

    /// The other tab takes its keys as soon as it is painted, also before anyone says that the way there is over.
    @Test func theTabThatComesTakesKeysAtOnce() async throws {
        let (store, _, first, tabs) = try await opened()
        let second = store.terminal(for: tabs[1])

        first.refuseKeys(true)
        second.took(over: 1)
        try attach(2).shell.onPainted()

        #expect(second.type("ls"))
        #expect(try attach(2).client.written == "ls")
        #expect(second.refusedInputs == 0)
    }

    /// The way was to another tab than the one that came in the end, and nobody says for the first that it is over: the
    /// change of tab ends it.
    @Test func aTabThatWasLeftTakesKeysOnceItIsBackInTheSurface() async throws {
        let (store, _, first, tabs) = try await opened()

        first.refuseKeys(true)
        store.terminal(for: tabs[1]).took(over: 1)
        first.took(over: 1)

        #expect(await eventually { (try? attach(3)) != nil })
        try attach(3).shell.onPainted()

        #expect(first.type("ls"))
        #expect(try attach(3).client.written == "ls")
        #expect(first.refusedInputs == 0)
    }

    /// `ctrl` for the next key, and the next key is not this tab's any more. One that is held can be let go.
    @Test func noModifierIsHeldInATabThatIsLeft() async throws {
        let (_, _, terminal, _) = try await opened()
        let shell = try attach(1).shell

        terminal.heldModifiers = .option
        terminal.refuseKeys(true)

        terminal.holdsControl = true
        #expect(terminal.heldModifiers == .option)
        #expect(shell.held == .option)
        #expect(terminal.refusedInputs == 1)

        terminal.heldModifiers = []
        #expect(shell.held.isEmpty)
        #expect(terminal.refusedInputs == 1)

        terminal.refuseKeys(false)
        terminal.holdsControl = true
        #expect(terminal.holdsControl)
    }

    /// The screen went on its way to the other tab, and nobody says any more that it is over.
    @Test func aTabThatWasLeftTakesKeysWhenItIsOpenedAgain() async throws {
        let (_, _, terminal, _) = try await opened()

        terminal.refuseKeys(true)
        terminal.disappeared(from: 1)
        terminal.appeared(in: 2, shownBy: bench.terminals)

        #expect(await eventually { terminal.takesInput || (try? attach(2)) != nil })

        if !terminal.takesInput {
            try attach(2).shell.onPainted()
        }

        #expect(terminal.type("ls"))
        #expect(terminal.refusedInputs == 0)
    }

    @Test func nothingIsTypedIntoATabThatIsNotAttached() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        // Not open at all.
        #expect(!terminal.press(.escape))
        #expect(terminal.refusedInputs == 1)

        terminal.appeared(in: 1, shownBy: bench.terminals)

        let (shell, client) = try attach(1)

        // Attaching: the client would keep what it is told for the connection that is still to come.
        #expect(!terminal.type("early"))
        shell.typeOnTheKeyboard("early too")
        #expect(terminal.refusedInputs == 3)

        shell.onPainted()

        #expect(terminal.type("now"))
        #expect(client.written == "now")

        // The other tab's terminal types nowhere.
        let other = store.terminal(for: tabs[1])

        #expect(!other.type("elsewhere"))
        #expect(other.refusedInputs == 1)
        #expect(client.written == "now")
    }

    @Test func anEmptyTextIsNothingToRefuse() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        #expect(terminal.type(""))
        #expect(terminal.send("", pressingReturn: false))
        #expect(terminal.refusedInputs == 0)
    }

    @Test func whatTheTerminalAnswersByItselfIsNeverCounted() async throws {
        let (store, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        shell.session.answer(Array("[I".utf8)[...])
        #expect(client.written == "[I")

        store.enteredBackground()
        shell.session.answer(Array("[O".utf8)[...])

        #expect(client.written == "[I")
        #expect(terminal.refusedInputs == 0)
        #expect(terminal.doubtfulInput == nil)
    }

    /// A key that made no bytes, as `ctrl` with a letter that has no control
    /// character, is nothing typed: nothing is written, refused, counted or in doubt.
    @Test func aKeyThatMadeNoBytesIsNothingTyped() async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        shell.session.write([])

        #expect(!client.calls.contains { if case .write = $0 { true } else { false } })

        client.lose(.connectionLost)
        shell.onLost()

        #expect(terminal.doubtfulInput == nil)
        #expect(!terminal.takesInput)

        shell.session.write([])

        #expect(terminal.refusedInputs == 0)
    }

    /// A page key alone scrolls what the terminal shows of a shell's own screen,
    /// which is no typing: it reaches the view on screen while the tab takes no
    /// input too, is not counted and leaves nothing in doubt. To a program that has
    /// the whole screen it is a key: sent, or refused and counted.
    @Test func aPageKeyScrollsWhetherOrNotTheTabTakesInput() async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.press(.pageUp))
        #expect(shell.calls.last == .press(.pageUp, []))
        #expect(client.written.isEmpty)

        shell.isOnAlternateScreen = true
        #expect(terminal.press(.pageDown))
        #expect(client.written == "<pageDown>")

        // With a modifier it is a key as any.
        #expect(terminal.press(.pageUp, with: .shift))
        #expect(client.written == "<pageDown><pageUp>")

        // The session answers, a while later.
        bench.timing.elapse(TabTimes().answer)
        try prints(1)

        // The connection goes: the picture stays, and still scrolls.
        client.lose(.connectionLost)
        shell.onLost()
        #expect(!terminal.takesInput)
        #expect(terminal.doubtfulInput == nil)

        shell.isOnAlternateScreen = false
        #expect(!terminal.press(.pageUp))
        #expect(shell.calls.last == .press(.pageUp, []))
        #expect(terminal.refusedInputs == 0)

        // What a program with the whole screen would be sent is refused and counted.
        shell.isOnAlternateScreen = true
        #expect(!terminal.press(.pageUp))
        #expect(terminal.refusedInputs == 1)
        #expect(client.written == "<pageDown><pageUp>")

        // As is any other key, which reaches no view.
        let asked = shell.calls.count

        #expect(!terminal.press(.up))
        #expect(shell.calls.count == asked)
        #expect(terminal.refusedInputs == 2)
    }

    /// Without a view on screen there is nothing to scroll.
    @Test func aPageKeyWithoutAViewIsRefused() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        terminal.appeared(in: 1, shownBy: bench.terminals)

        #expect(!terminal.press(.pageUp))
        #expect(terminal.refusedInputs == 1)
        #expect(try attach(1).shell.calls == [.attach(surface: 1)])
    }

    @Test func ctrlIsHeldForOneKey() async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, _) = try attach(1)

        terminal.holdsControl = true

        #expect(shell.holdsControl)
        #expect(terminal.holdsControl)

        shell.typeOnTheKeyboard("c")
        #expect(terminal.holdsControl)

        #expect(terminal.press(.character("c")))
        #expect(!terminal.holdsControl)
        #expect(!shell.holdsControl)
    }

    /// A message is no key: `ctrl` that is held is let go before the message is
    /// handed over, and neither the paste nor its Return takes it.
    @Test func aMessageLetsCtrlGoAndItsReturnDoesNotTakeIt() async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        terminal.holdsControl = true
        #expect(shell.holdsControl)

        var usedByAKey = false
        let before = shell.onHeldUsed

        shell.onHeldUsed = {
            usedByAKey = true
            before()
        }

        #expect(terminal.send("git status"))

        #expect(!usedByAKey)
        #expect(!terminal.holdsControl)
        #expect(!shell.holdsControl)
        #expect(shell.calls.suffix(2) == [.paste("git status"), .press(.enter, [])])
        #expect(client.written == "git status<enter>")

        // A message that is refused leaves it held.
        terminal.holdsControl = true
        client.lose(.connectionLost)
        shell.onLost()

        #expect(!terminal.send("later"))
        #expect(terminal.holdsControl)
    }

    /// `ctrl` is the tab's, whichever view it has: used up in one, it is let go in
    /// all, and a fresh view holds what the terminal holds.
    @Test func ctrlIsLetGoInEveryViewOfTheTab() async throws {
        let (store, machine, terminal, _) = try await opened()
        let old = try attach(1)

        store.enteredBackground()
        #expect(await eventually { bench.ssh.open == 0 })
        store.becameActive()
        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)
        #expect(await eventually { machine.standing == .connected })

        let fresh = try attach(2)

        // Held while the old view is still the picture and the fresh one waits for its paint.
        terminal.holdsControl = true

        #expect(old.shell.holdsControl)
        #expect(fresh.shell.holdsControl)

        old.shell.useHeld()

        #expect(!terminal.holdsControl)
        #expect(!fresh.shell.holdsControl)

        // Held before a view is there at all, the view that comes holds it.
        terminal.holdsControl = true
        fresh.shell.holdsControl = false
        fresh.shell.onPainted()

        #expect(fresh.shell.holdsControl)
    }

    @Test func severalModifiersAreHeldAtOnceAndGoWithOneKey() async throws {
        let (_, _, terminal, _) = try await opened()
        let shell = try attach(1).shell

        terminal.heldModifiers = .shift
        terminal.holdsControl = true

        #expect(terminal.heldModifiers == [.shift, .control])
        #expect(shell.held == [.shift, .control])

        terminal.holdsControl = false

        #expect(shell.held == .shift)

        terminal.holdsControl = true
        #expect(terminal.press(.tab))

        #expect(terminal.heldModifiers.isEmpty)
        #expect(shell.held.isEmpty)
    }

    /// The wish for the keyboard is kept until there is a view to give it to, and
    /// asserted again for every view that takes the picture's place, and when the
    /// picture moves to another surface.
    @Test func theWishForTheKeyboardIsAssertedForEveryViewThatComes() async throws {
        let (store, machine, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        terminal.isFocused = true
        #expect(!terminal.isFocused)

        terminal.appeared(in: 1, shownBy: bench.terminals)

        let first = try attach(1)

        #expect(first.shell.calls == [.attach(surface: 1)])

        first.shell.onPainted()

        #expect(first.shell.calls == [.attach(surface: 1), .place(surface: 1), .focus(true)])
        #expect(terminal.isFocused)

        terminal.appeared(in: 2, shownBy: bench.terminals)

        #expect(first.shell.calls.suffix(2) == [.place(surface: 2), .focus(true)])

        store.enteredBackground()
        #expect(await eventually { bench.ssh.open == 0 })
        store.becameActive()
        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)
        #expect(await eventually { machine.standing == .connected })

        let fresh = try attach(2)

        fresh.shell.onPainted()

        #expect(fresh.shell.calls == [.attach(surface: 2), .place(surface: 2), .focus(true)])

        // Taken away by the person, it is given to no view that comes.
        terminal.isFocused = false
        #expect(fresh.shell.calls.last == .focus(false))

        terminal.disappeared(from: 2)

        #expect(fresh.shell.calls.suffix(2) == [.focus(false), .place(surface: 1)])
    }

    /// The engine gives the keyboard back by itself only where nothing else has it:
    /// a text field that took it while the view was not there keeps it, and the
    /// wish went with it, so no view that comes later takes it either.
    @Test func theKeyboardAFieldTookIsNotTakenBackByAViewThatComes() async throws {
        let (store, _, tabs) = try await connected()
        let terminal = store.terminal(for: tabs[0])

        terminal.isFocused = true
        terminal.appeared(in: 1, shownBy: bench.terminals)

        let first = try attach(1)

        first.shell.isKeyboardElsewhere = true
        first.shell.onPainted()

        #expect(first.shell.calls.last == .focus(true))
        #expect(!terminal.isFocused)

        // The wish is gone: moved to a second surface, the view asks for nothing.
        first.shell.isKeyboardElsewhere = false
        terminal.appeared(in: 2, shownBy: bench.terminals)

        #expect(first.shell.calls.last == .place(surface: 2))
        #expect(!terminal.isFocused)

        // On the person's word it is taken.
        terminal.isFocused = true

        #expect(first.shell.calls.last == .focus(true))
        #expect(terminal.isFocused)
        #expect(store.disagreements.isEmpty)
    }

    /// A message counts as arrived once the session prints something a while after it, and each
    /// by itself.
    @Test func aMessageIsInDoubtUntilTheSessionPrintsAfterIt() async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.send("the first"))
        bench.timing.elapse(TabTimes().answer)
        try prints(1)
        #expect(terminal.send("the second"))

        client.lose(.connectionLost)
        shell.onLost()

        #expect(terminal.messageInDoubt?.text == "the second")
        #expect(client.written == "the first<enter>the second<enter>")
    }

    /// What the session printed a while after is its answer.
    @Test func whatTheSessionPrintedAWhileAfterIsNotInDoubt() async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.send("a message"))
        #expect(terminal.type("q"))
        bench.timing.elapse(TabTimes().answer)
        try prints(1)

        client.lose(.connectionLost)
        shell.onLost()

        #expect(terminal.doubtfulInput == nil)
        #expect(terminal.messageInDoubt == nil)
    }

    /// Two that are sent quickly, and nothing is printed behind either: once only the
    /// second was told.
    @Test func bothOfTwoMessagesThatWereSentQuicklyAreInDoubt() async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.send("the first"))
        #expect(terminal.send("the second"))

        client.lose(.connectionLost)
        shell.onLost()

        #expect(terminal.messageInDoubt?.text == "the first")

        terminal.messageInDoubt = nil
        #expect(terminal.messageInDoubt?.text == "the second")
    }

    /// How long a link that stopped carrying takes to be found out follows the
    /// proof's time the connections were given: with a longer one, what a print
    /// followed at once is still in doubt when the usual time is over.
    @Test func whatWasTypedIsSettledByTheProofsTimeTheConnectionsWereGiven() async throws {
        bench.times.proof = .seconds(10)

        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.type("q"))
        try prints(1)
        bench.timing.elapse(TabTimes().foundOut(proof: ConnectionTimes().proof))

        client.lose(.connectionLost)
        shell.onLost()

        #expect(terminal.doubtfulInput == .keys)
    }

    /// Keys behind a message have a moment of their own. A message that was answered
    /// by the time a key is echoed is settled, and the key is what is in doubt when
    /// the connection goes: the message does not go back into the box, to be sent a
    /// second time. One the session printed nothing after stays the message.
    @Test(arguments: [true, false])
    func aKeyBehindAMessageKeepsItInDoubtOnlyWhileTheMessageIsUnsettledItself(isAnswered: Bool) async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.send("deploy"))

        if isAnswered {
            try prints(1)
        }

        bench.timing.elapse(TabTimes().answer)
        #expect(terminal.press(.up))

        if isAnswered {
            try prints(1)
        }

        client.lose(.connectionLost)
        shell.onLost()

        #expect(terminal.doubtfulInput == (isAnswered ? .keys : nil))
        #expect(terminal.messageInDoubt?.text == (isAnswered ? nil : "deploy"))
        #expect(client.written == "deploy<enter><up>")
    }

    /// A print that comes right after what was typed may have been on its way, as a
    /// spinner's next frame: when the connection goes without the session's word,
    /// what was typed is in doubt all the same. Where the session spoke last, as
    /// one that another Zutto took, what it printed after counts.
    @Test(arguments: [SessionLoss.connectionLost, .replaced])
    func whatTheSessionPrintedRightAfterSettlesNothingWhenTheConnectionGoes(loss: SessionLoss) async throws {
        let (_, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.send("deploy"))
        try prints(1)

        client.lose(loss)
        shell.onLost()

        #expect(terminal.messageInDoubt?.text == (loss == .connectionLost ? "deploy" : nil))
    }

    /// The same when the app is left right behind such a print: the machine is
    /// asked how the attach ended, and what was typed is in doubt unless it says
    /// that its side read everything. Without that question it would be thrown
    /// away with the link that is given up, and nobody told.
    @Test(arguments: [true, false])
    func whatWasTypedRightBeforeAPrintAndLeavingIsInDoubtUnlessTheMachineReadIt(endsInOrder: Bool) async throws {
        let (store, _, terminal, _) = try await opened()

        bench.tabClients.endsInOrder = endsInOrder

        #expect(terminal.send("deploy"))
        try prints(1)
        store.enteredBackground()

        #expect(await eventually { bench.tabClients.forgotten == [1] })
        #expect(await eventually { store.state.tab.asked.isEmpty })
        #expect(terminal.messageInDoubt?.text == (endsInOrder ? nil : "deploy"))
    }

    /// An app that is left gives its time back only behind the machine's answer, so
    /// that what is in doubt is known before the system halts it.
    @Test func leavingWaitsForTheMachinesAnswerBeforeItGivesItsTimeBack() async throws {
        let (store, _, terminal, _) = try await opened()

        bench.tabClients.holdsItsAnswers = true

        #expect(terminal.type("make"))
        store.enteredBackground()

        #expect(store.state.tab.asked == [1])
        #expect(await eventually { bench.ssh.open == 0 && bench.tabClients.awaited == 1 && store.state.timeHeldFor == .answers })
        await settle()

        // The links are closed, and the time is still held.
        #expect(bench.background.isHeld)
        #expect(bench.background.ended == 0)
        #expect(store.state.timeHeldFor == .answers)

        bench.tabClients.answer(false)

        #expect(await eventually { bench.background.ended == 1 })
        #expect(terminal.doubtfulInput == .keys)
        #expect(store.state.tab.asked.isEmpty)
        #expect(store.state.timeHeldFor == .nothing)
    }

    /// When the system says that the time ends, nothing is waited for.
    @Test func whenTheSystemEndsTheTimeNoAnswerIsWaitedFor() async throws {
        let (store, _, terminal, _) = try await opened()

        bench.tabClients.holdsItsAnswers = true

        #expect(terminal.type("make"))
        store.enteredBackground()
        #expect(await eventually { bench.tabClients.awaited == 1 })

        bench.background.runOut()

        #expect(bench.background.ended == 1)
        #expect(store.state.timeHeldFor == .nothing)

        // The answer that comes later is still taken, while the app is not halted.
        bench.tabClients.answer(false)

        #expect(await eventually { terminal.doubtfulInput == .keys })
    }

    /// Typed right before the app is left: it arrived when the machine says that
    /// the program of the closed attach read everything, and is in doubt otherwise.
    @Test(arguments: [true, false])
    func whatWasTypedRightBeforeLeavingIsInDoubtUnlessTheMachineReadIt(endsInOrder: Bool) async throws {
        let (store, _, terminal, _) = try await opened()

        bench.tabClients.endsInOrder = endsInOrder

        #expect(terminal.type("make"))
        store.enteredBackground()

        #expect(await eventually { bench.tabClients.forgotten == [1] })
        #expect(terminal.doubtfulInput == (endsInOrder ? nil : .keys))
    }

    /// What is in doubt is the tab's: it stays while something hides the surface for
    /// a moment, as a full-screen cover or a screen pushed on top, and while the
    /// tab's screen is closed, until the person dealt with it.
    @Test func whatIsInDoubtOutlivesItsSurface() async throws {
        let (store, _, terminal, tabs) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.send("deploy"))
        client.lose(.connectionLost)
        shell.onLost()
        #expect(terminal.messageInDoubt?.text == "deploy")

        terminal.disappeared(from: 1)
        #expect(await eventually { store.state.tab.open == nil })
        #expect(terminal.messageInDoubt?.text == "deploy")

        // Another tab is opened meanwhile, and says nothing of it.
        let other = store.terminal(for: tabs[1])

        other.appeared(in: 2, shownBy: bench.terminals)
        #expect(other.messageInDoubt == nil)
        other.disappeared(from: 2)
        #expect(await eventually { store.state.tab.open == nil })

        terminal.appeared(in: 1, shownBy: bench.terminals)
        #expect(terminal.messageInDoubt?.text == "deploy")

        // A screen that kept nothing gets it with a fresh object too.
        #expect(store.messages.inDoubt(in: tabs[0])?.text == "deploy")

        terminal.messageInDoubt = nil
        #expect(terminal.messageInDoubt == nil)
    }

    /// A message is sent and its screen is closed at once, and the machine does not
    /// say that its side ended the ordinary way: the doubt is told when it is known,
    /// though the tab is no longer open then.
    @Test func aMessageSentRightBeforeItsScreenWentIsInDoubtWhenTheMachineDoesNotSayItArrived() async throws {
        let (store, _, terminal, _) = try await opened()

        bench.tabClients.endsInOrder = false

        #expect(terminal.send("deploy"))
        terminal.disappeared(from: 1)

        #expect(await eventually { bench.tabClients.forgotten == [1] })
        #expect(await eventually { terminal.messageInDoubt?.text == "deploy" })
        #expect(store.state.tab.open == nil)

        terminal.appeared(in: 1, shownBy: bench.terminals)

        #expect(terminal.messageInDoubt?.text == "deploy")
    }

    /// A message is sent and its screen closed at once, and the machine takes
    /// seconds to say how that attach ended. The tab is opened again meanwhile, a
    /// second message is sent through its new attach, and that connection goes.
    /// Whichever is known first, neither takes the other's place: each comes back by
    /// itself, the one that was sent first before the other once both are known.
    @Test(arguments: [true, false])
    func theMessagesOfATabsTwoAttachesAreBothTold(theEarlierIsHeardFirst: Bool) async throws {
        let (store, _, terminal, _) = try await opened()

        bench.tabClients.holdsItsAnswers = true

        #expect(terminal.send("m1"))
        terminal.disappeared(from: 1)

        #expect(await eventually { bench.tabClients.awaited == 1 })
        #expect(store.state.tab.asked == [1])

        // Opened again, with an attach of its own.
        terminal.appeared(in: 1, shownBy: bench.terminals)

        let (shell, client) = try attach(2)

        shell.onPainted()
        #expect(terminal.takesInput)
        #expect(terminal.send("m2"))

        if theEarlierIsHeardFirst {
            bench.tabClients.answer(false)
            #expect(await eventually { terminal.messageInDoubt?.text == "m1" })
        }

        client.lose(.connectionLost)
        shell.onLost()

        if !theEarlierIsHeardFirst {
            #expect(terminal.messageInDoubt?.text == "m2")

            bench.tabClients.answer(false)
        }

        #expect(await eventually { store.state.tab.asked.isEmpty })
        #expect(terminal.messageInDoubt?.text == "m1")

        terminal.messageInDoubt = nil
        #expect(terminal.messageInDoubt?.text == "m2")

        terminal.messageInDoubt = nil
        #expect(terminal.messageInDoubt == nil)
    }

    /// What is in doubt of a tab that is gone is forgotten.
    @Test func whatIsInDoubtGoesWithItsTab() async throws {
        let (store, _, terminal, _) = try await opened()
        let (shell, client) = try attach(1)

        #expect(terminal.send("deploy"))
        client.lose(.connectionLost)
        shell.onLost()
        terminal.disappeared(from: 1)
        #expect(await eventually { store.state.tab.open == nil })
        #expect(terminal.messageInDoubt != nil)

        let closed = Self.catalog.sessions[0]

        agent.agent.catalog?.sessions.remove(at: 0)
        agent.agent.catalog?.revision = 8
        agent.agent.happen(.session(CatalogEvent.sessionClosedWord, closed, revision: 8))

        #expect(await eventually { terminal.messageInDoubt == nil })
    }

    /// The machine goes silent while somebody types: what is typed until the doubt
    /// is taken, then refused, and in doubt once the link is given up.
    @Test func typingIntoAMachineThatWentSilentIsRefusedOnceInDoubtAndThenDoubtful() async throws {
        let (store, machine, terminal, _) = try await opened()
        let (shell, client) = try attach(1)
        let link = try #require(bench.ssh.links.last)
        let asker = try #require(store.connections.asker(for: machine.id))

        _ = await asker.whenOpen()

        #expect(terminal.type("before the doubt"))

        asker.doubt()
        #expect(await eventually { !terminal.takesInput })
        #expect(!terminal.type("in doubt"))

        link.prove(false)

        #expect(await eventually { machine.standing != .connected })

        client.lose(.connectionLost)
        shell.onLost()

        #expect(terminal.doubtfulInput == .keys)
        #expect(terminal.refusedInputs == 1)
        #expect(client.written == "before the doubt")
        #expect(terminal.hasPicture)

        if case .reconnecting = terminal.cover {} else {
            Issue.record("the cover is \(String(describing: terminal.cover))")
        }
    }

    // MARK: Seen

    /// Showing a tab's terminal marks what its program finished at as seen, as on
    /// the Mac: its dot is quiet until the program says something else.
    @Test func showingATabsTerminalMarksItsOutcomeAsSeen() async throws {
        let (store, _, tabs) = try await connected()
        let tab = try #require(store.tab(tabs[0]))
        let done = [CatalogProgramStatus(id: "", state: "done", app: "claude")]
        let working = [CatalogProgramStatus(id: "", state: "working", app: "claude")]

        agent.agent.happen(.status([Self.first: done, Self.second: done]))

        #expect(await eventually { tab.signal == .finished })
        #expect(store.tabsWithNews.map(\.id) == tabs)
        #expect(store.counts[.finished] == 2)

        let terminal = store.terminal(for: tabs[0])

        terminal.appeared(in: 1, shownBy: bench.terminals)

        // Not seen while it is still covered.
        #expect(tab.signal == .finished)

        try attach(1).shell.onPainted()

        #expect(tab.signal == .idle)
        #expect(store.tabsWithNews.map(\.id) == [tabs[1]])
        #expect(store.counts[.finished] == 1)

        // What it finishes at next, while it is shown, is seen at once.
        agent.agent.happen(.status([Self.first: working]))
        #expect(await eventually { tab.signal == .working })
        agent.agent.happen(.status([Self.first: done]))
        #expect(await eventually { tab.signal == .idle })

        // And news again once nobody looks.
        terminal.disappeared(from: 1)
        #expect(await eventually { store.state.tab.open == nil })
        agent.agent.happen(.status([Self.first: working]))
        #expect(await eventually { tab.signal == .working })
        agent.agent.happen(.status([Self.first: done]))
        #expect(await eventually { tab.signal == .finished })
    }

    /// The person saw that the program finished, went back to the list and left
    /// the app. The program worked on and finished again meanwhile, and nobody
    /// heard it work: the moment the outcome began says that it is another one.
    @Test func whatFinishedAgainWhileTheAppWasAwayIsNews() async throws {
        let (store, machine, tabs) = try await connected()
        let tab = try #require(store.tab(tabs[0]))
        let before = [CatalogProgramStatus(id: "", state: "done", app: "claude", entered: ["done": 1_800_000_000_000])]
        let working = [CatalogProgramStatus(id: "", state: "working", app: "claude", entered: ["working": 1_800_001_000_000])]
        let after = [CatalogProgramStatus(id: "", state: "done", app: "claude", entered: ["done": 1_800_003_600_000])]

        agent.agent.happen(.status([Self.first: before]))
        #expect(await eventually { tab.signal == .finished })

        let terminal = store.terminal(for: tabs[0])

        terminal.appeared(in: 1, shownBy: bench.terminals)
        try attach(1).shell.onPainted()
        #expect(tab.signal == .idle)

        terminal.disappeared(from: 1)
        #expect(await eventually { store.state.tab.open == nil })

        // Left and back with nothing new: it stays seen.
        await leaveAndReturn(store, machine)
        #expect(tab.signal == .idle)
        #expect(store.tabsWithNews.isEmpty)

        await leaveAndReturn(store, machine) {
            agent.agent.happen(.status([Self.first: working]))
            agent.agent.happen(.status([Self.first: after]))
        }

        #expect(await eventually { tab.signalSince == Date(timeIntervalSince1970: 1_800_003_600) })
        #expect(tab.signal == .finished)
        #expect(store.tabsWithNews.map(\.id) == [tabs[0]])
    }

    /// What the engine cannot know: a machine that says no moments says the same
    /// outcome the same way each time, and a second one that came while the app was
    /// away stays seen.
    @Test func withoutMomentsWhatFinishedAgainUnheardStaysSeen() async throws {
        let (store, machine, tabs) = try await connected()
        let tab = try #require(store.tab(tabs[0]))
        let done = [CatalogProgramStatus(id: "", state: "done", app: "claude")]

        agent.agent.happen(.status([Self.first: done]))
        #expect(await eventually { tab.signal == .finished })

        let terminal = store.terminal(for: tabs[0])

        terminal.appeared(in: 1, shownBy: bench.terminals)
        try attach(1).shell.onPainted()
        terminal.disappeared(from: 1)
        #expect(await eventually { store.state.tab.open == nil })

        await leaveAndReturn(store, machine) {
            agent.agent.happen(.status([Self.first: [CatalogProgramStatus(id: "", state: "working", app: "claude")]]))
            agent.agent.happen(.status([Self.first: done]))
        }

        #expect(tab.signal == .idle)
    }

    /// An outcome that comes while something covers the terminal is not seen: the
    /// person does not see the terminal then.
    @Test func anOutcomeUnderACoverIsNotSeen() async throws {
        let (store, _, terminal, tabs) = try await opened()
        let tab = try #require(store.tab(tabs[0]))

        sessionEnds(.lost)
        #expect(await eventually { terminal.cover == .ended(.lost) })

        agent.agent.happen(.status([Self.first: [CatalogProgramStatus(id: "", state: "error", app: "claude")]]))

        #expect(await eventually { tab.signal == .failed })
        await settle()
        #expect(tab.signal == .failed)
        #expect(store.tabsWithNews.map(\.id) == [tabs[0]])
    }

    /// One machine listed under two names: what the person saw in the tab opened
    /// from the second name's list is seen under the first name too.
    @Test func seenUnderOneNameOfAMachineIsSeenUnderTheOther() async throws {
        let (store, machine, tabs) = try await connected()
        let done = [CatalogProgramStatus(id: "", state: "done", app: "claude")]

        agent.agent.happen(.status([Self.first: done]))
        #expect(await eventually { store.tab(tabs[0])?.signal == .finished })

        let other = bench.agents["attic.lan"]

        other.agent.catalog = Self.catalog
        other.agent.happen(.status([Self.first: done]))

        let id = try #require(store.addAndSave(.sample("Attic", host: "attic.lan")))

        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)

        let second = try #require(store.machine(id))

        #expect(await eventually { second.standing == .connected })
        #expect(second.sameAs == machine.id)
        #expect(store.tabsWithNews.map(\.id) == [tabs[0]])

        let there = WorkspaceTab.ID(machine: id, session: Self.first)
        let terminal = store.terminal(for: there)

        terminal.appeared(in: 1, shownBy: bench.terminals)
        try attach(1).shell.onPainted()

        #expect(terminal.cover == nil)
        #expect(store.tab(there)?.signal == .idle)
        #expect(store.tab(tabs[0])?.signal == .idle)
        #expect(store.tabsWithNews.isEmpty)

        // Kept once, and gone with the last of the names.
        #expect(store.state.seen.count == 1)
        terminal.disappeared(from: 1)
        store.remove(id)
        #expect(store.state.seen.count == 1)
        store.remove(machine.id)
        #expect(store.state.seen.isEmpty)
    }

    // MARK: Edges

    /// Left and back in the same moment, before anything was closed: the attach is
    /// let go of all the same, and a fresh one takes what is typed.
    @Test func leavingAndComingBackAtOnceAttachesAFreshView() async throws {
        let (store, machine, terminal, _) = try await opened()
        let first = try attach(1)

        #expect(terminal.type("a"))
        store.enteredBackground()
        store.becameActive()

        #expect(first.client.isClosed)
        #expect(!terminal.type("b"))

        #expect(await eventually { bench.ssh.held == 1 || bench.tabClients.attaches.count == 2 })

        if bench.ssh.held == 1 {
            bench.ssh.answer(.loggedIn)
        }

        #expect(await eventually { machine.standing == .connected })
        #expect(await eventually { bench.tabClients.attaches.count == 2 })

        let second = try attach(2)

        second.shell.onPainted()

        #expect(terminal.cover == nil)
        #expect(terminal.type("c"))
        #expect(first.client.written == "a")
        #expect(second.client.written == "c")
        #expect(bench.tabClients.attaches.count == 2)
    }

    /// The store is dropped under an attached tab that a screen still holds: its
    /// session is let go of, and the terminal's object does nothing any more.
    @Test func aTerminalWhoseStoreWentDoesNothing() async throws {
        let terminal = try await opened().terminal
        let first = try attach(1)

        #expect(terminal.type("a"))
        kept.store = nil
        await settle()

        #expect(first.client.isClosed)
        #expect(!terminal.press(.enter))
        #expect(!terminal.send("later"))
        terminal.tryAgain()
        terminal.showHere()
        terminal.startAgain()
        terminal.disappeared(from: 1)
        terminal.isFocused = true
        terminal.holdsControl = true
        await settle()

        #expect(first.client.written == "a")
        #expect(bench.tabClients.attaches.count == 1)
    }

    /// Taken by another Zutto, then the app is left and comes back: it is still the
    /// other's, and nothing is taken until no window shows it any more.
    @Test func aTakenTabStaysTakenOverLeavingAndReturning() async throws {
        let (store, machine, terminal, _) = try await opened()
        let first = try attach(1)

        first.client.lose(.replaced)
        first.shell.onLost()
        #expect(terminal.cover == .shownElsewhere)

        await leaveAndReturn(store, machine)

        #expect(terminal.cover == .shownElsewhere)
        #expect(bench.tabClients.attaches.count == 1)

        agent.agent.happen(.status([:], windows: [Self.first: ""]))

        #expect(await eventually { bench.tabClients.attaches.count == 2 })
        #expect(bench.tabClients.attaches.last?.takingBack == false)
    }
}
