//
//  TabsRemoteTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay

/// The tabs of a workspace on another machine. Each is a session there, and what this
/// Mac knows of a tab's shell is not about it: no directory is asked for or recorded,
/// no Claude Code session is looked up, kept or brought back, and a new session takes
/// a tab's place only when its machine said that the old one is gone.
struct TabsRemoteTests {
    private static let playground = RemoteMachine.sample(name: "Playground")
    private static let session = SessionID(build: .debug, uuid: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!)
    private static let notReached = SessionLaunchError.hostNotReached(reason: "ssh: no route to host")

    private let host = WorkspaceHost.machine(playground)

    /// The settings that would ask the most of a tab on this Mac: new tabs start where
    /// the selected one is, and Claude Code sessions are kept and brought back, while
    /// this Mac's own tabs keep to the old view.
    private let config = Config(values: [
        "background-sessions": ["false"],
        "tab-inherit-working-directory": ["true"],
        "tab-restore-claude-code-session": ["true"],
    ])

    /// A workspace on the playground with one tab that has a session and a view.
    private func makeWorkspace(_ relay: TabRelay = TabRelay(session: TabsRemoteTests.session)) -> Workspace {
        var workspace = Workspace.sample(tabs: [1], selected: 1, machine: "Playground")

        workspace.tabs[0].relay = relay

        return workspace
    }

    // MARK: A new tab

    /// Where the selected tab's shell is there, this Mac cannot tell: the tab is
    /// added at once, behind the relay whatever the settings say, and its session is
    /// started on the machine.
    @Test func newTabIsAddedAtOnceAsASessionOnTheMachine() {
        var workspace = makeWorkspace()

        #expect(config.newTabsInheritDirectory)
        #expect(!config.usesBackgroundSessions)

        expect(.newTab, on: &workspace, config: config, host: host, effects: [.startSession(tabID(2), .relayed, on: .machine(Self.playground))]) {
            $0.tabs.append(WorkspaceTab(id: tabID(2), relay: TabRelay()))
            $0.selectedTab = tabID(2)
            $0.createdTabCount = 2
        }
    }

    /// A directory that was asked for before the workspace's machine was known as
    /// one is not the tab's either.
    @Test func newTabOnAMachineIsGivenNoDirectory() {
        var workspace = makeWorkspace()

        expect(
            .newTabDirectoryChecked("/Users/me/Projects"),
            on: &workspace,
            config: config,
            host: host,
            effects: [.startSession(tabID(2), .relayed, on: .machine(Self.playground))]
        ) {
            $0.tabs.append(WorkspaceTab(id: tabID(2), relay: TabRelay()))
            $0.selectedTab = tabID(2)
            $0.createdTabCount = 2
        }
    }

    @Test(arguments: [WorkspaceHost.Reason.switchedOff, .notListed])
    func workspaceWhoseMachineCannotBeWorkedOnGetsNoNewTab(reason: WorkspaceHost.Reason) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: .rejoining))

        expect(.newTab, on: &workspace, config: config, host: .unavailable("Playground", reason))
        expect(.newTabDirectoryChecked(nil), on: &workspace, config: config, host: .unavailable("Playground", reason))
    }

    // MARK: Claude Code

    /// The dot and the logo come from what the program reports, which is recorded.
    /// Which session it is, is never asked: Claude Code is listed on this Mac.
    @Test func claudeCodeOnAMachineIsShownAndItsSessionIsNeverAskedFor() {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(1), .programStatusChanged(.claudeCode())), on: &workspace, config: config, host: host) {
            $0.tabs[0].status = .claudeCode()
        }

        #expect(workspace.isRunningClaudeCode)
        #expect(workspace.iconKind == .claudeLogo)
    }

    @Test func claudeCodeSessionThatWasFoundIsNotKeptForATabOnAMachine() {
        var workspace = makeWorkspace()

        workspace.tabs[0].status = .claudeCode()

        expect(.claudeSessionFound(tabID(1), ClaudeSession(id: "abc")), on: &workspace, config: config, host: host)
    }

    /// Nothing is ever typed into a tab on another machine to bring a session back,
    /// also when the tab holds one, as a file changed by hand might give it.
    @Test func nothingIsBroughtBackInATabOnAMachine() {
        var workspace = makeWorkspace()

        workspace.tabs[0].claudeSession = ClaudeSession(id: "abc")

        expect(.claudeSessionChecked(tabID(1), canResume: true), on: &workspace, config: config, host: host)
        expect(.claudeSessionChecked(tabID(1), canResume: false), on: &workspace, config: config, host: host)
    }

    @Test func sessionATabOnAMachineHoldsIsDroppedWithTheNextReport() {
        var workspace = makeWorkspace()

        workspace.tabs[0].claudeSession = ClaudeSession(id: "abc")

        expect(.terminal(tabID(1), .programStatusChanged(.claudeCode())), on: &workspace, config: config, host: host) {
            $0.tabs[0].status = .claudeCode()
            $0.tabs[0].claudeSession = nil
        }
    }

    // MARK: Directories

    @Test func noDirectoryIsRecordedForATabOnAMachine() {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(1), .commandEntered(directory: "/Users/me")), on: &workspace, config: config, host: host)
    }

    // MARK: A session that is gone, and one that is not known to be

    /// The machine answered, and the session is not there: the tab gets a new one, on
    /// that machine, behind the relay, and nothing is brought back in it.
    @Test(arguments: [SessionLoss.unreachable, .sessionEnded])
    func sessionThatIsGoneFromItsMachineIsReplacedByANewOneThere(loss: SessionLoss) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: .rejoining, outcomeSeenBefore: .done))

        workspace.tabs[0].claudeSession = ClaudeSession(id: "abc")

        expect(
            .terminal(tabID(1), .sessionLost(loss)),
            on: &workspace,
            config: config,
            host: host,
            effects: [.endSession(tabID(1)), .startSession(tabID(1), .relayed, on: .machine(Self.playground))]
        ) {
            $0.tabs[0].relay = TabRelay()
            $0.tabs[0].claudeSession = nil
        }
    }

    /// A machine that was not reached says nothing about its sessions, and neither
    /// does a program there that is missing, a connection that was lost or a session
    /// that does not answer: the tab says what happened, and nothing is started.
    @Test(arguments: [
        SessionLoss.couldNotReach(notReached),
        .couldNotReach(.toolMissing),
        .couldNotReach(.toolTooOld),
        .connectionLost,
        .noAnswer,
        .protocolError,
        .otherVersion,
        .replaced,
    ])
    func sessionThatIsNotKnownToBeGoneIsNeverReplaced(loss: SessionLoss) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: .rejoining))

        expect(.terminal(tabID(1), .sessionLost(loss)), on: &workspace, config: config, host: host, effects: [.attachTerminal(tabID(1))]) {
            $0.tabs[0].relay?.phase = .lost(loss)
        }
    }

    /// The list changed while the answer was on its way: nothing is started on a
    /// machine that cannot be worked on.
    @Test func sessionThatIsGoneIsNotReplacedWhileItsMachineCannotBeWorkedOn() {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: .rejoining))

        expect(
            .terminal(tabID(1), .sessionLost(.unreachable)),
            on: &workspace,
            config: config,
            host: .unavailable("Playground", .notListed),
            effects: [.attachTerminal(tabID(1))]
        ) {
            $0.tabs[0].relay?.phase = .lost(.unreachable)
        }
    }

    // MARK: Reconnecting

    /// A session that may run is connected to again: the tab goes back to finding
    /// it, as after a launch, and what is left of the try before is let go of.
    @Test(arguments: [SessionLoss.couldNotReach(notReached), .connectionLost, .noAnswer])
    func reconnectingATabThatLostItsConnectionFindsItsSessionAgain(loss: SessionLoss) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: .lost(loss), viewCount: 2))

        workspace.tabs[0].title = "top"
        workspace.tabs[0].status = ProgramStatus(program: "make", activity: .done)
        workspace.tabs[0].outcomeWasSeen = true
        workspace.tabs[0].search = TabSearch()

        expect(
            .tab(tabID(1), .reconnect),
            on: &workspace,
            config: config,
            host: host,
            effects: [
                .search(.clear, in: tabID(1)),
                .letGoOfSession(tabID(1)),
                .rejoinSession(tabID(1), Self.session, on: .machine(Self.playground)),
            ]
        ) {
            $0.tabs[0].relay = TabRelay(session: Self.session, phase: .rejoining, outcomeSeenBefore: .done, viewCount: 2)
            $0.tabs[0].status = nil
            $0.tabs[0].outcomeWasSeen = false
            $0.tabs[0].search = nil
        }
    }

    /// A session that could not be started is started anew, under a new name.
    @Test(arguments: [
        SessionLoss.couldNotStart(notReached),
        .couldNotStart(.toolMissing),
        .couldNotStart(.toolTooOld),
        .couldNotStart(.startFailed(status: 69, message: "")),
    ])
    func reconnectingATabWhoseSessionCouldNotBeStartedStartsOneAnew(loss: SessionLoss) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: .lost(loss), viewCount: 2))

        expect(
            .tab(tabID(1), .reconnect),
            on: &workspace,
            config: config,
            host: host,
            effects: [.letGoOfSession(tabID(1)), .startSession(tabID(1), .relayed, on: .machine(Self.playground))]
        ) {
            $0.tabs[0].relay = TabRelay()
        }
    }

    /// A session that ended, one another Hangar shows and one that speaks otherwise
    /// are not made better by trying again.
    @Test(arguments: [SessionLoss.sessionEnded, .unreachable, .replaced, .protocolError, .otherVersion])
    func reconnectingATabWithAnyOtherLossDoesNothing(loss: SessionLoss) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: .lost(loss)))

        expect(.tab(tabID(1), .reconnect), on: &workspace, config: config, host: host)
    }

    @Test(arguments: [TabRelayPhase.attached, .detached, .rejoining])
    func reconnectingATabThatHasNotLostItsSessionDoesNothing(phase: TabRelayPhase) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: phase))

        expect(.tab(tabID(1), .reconnect), on: &workspace, config: config, host: host)
    }

    @Test func reconnectingOnAMachineThatCannotBeWorkedOnDoesNothing() {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: .lost(.connectionLost)))

        expect(.tab(tabID(1), .reconnect), on: &workspace, config: config, host: .unavailable("Playground", .notListed))
    }

    /// A tab on this Mac has nothing to connect to again.
    @Test func reconnectingATabOnThisMacDoesNothing() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].relay = TabRelay(session: Self.session, phase: .lost(.noAnswer))

        expect(.tab(tabID(1), .reconnect), on: &workspace, config: config)
    }

    @Test func reconnectingATabThatIsGoneDoesNothing() {
        var workspace = makeWorkspace()

        expect(.tab(tabID(7), .reconnect), on: &workspace, config: config, host: host)
    }

    // MARK: Closing

    /// A tab that speaks to its session tells it to end, and nothing more is asked.
    @Test(arguments: [TabRelayPhase.attached, .detached])
    func closingATabThatSpeaksToItsSessionEndsItThroughTheProtocol(phase: TabRelayPhase) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: phase))

        expectClosing([tabID(1)], on: &workspace, host: host, effects: [.endSession(tabID(1))]) {
            $0.tabs = []
            $0.selectedTab = nil
        }
    }

    /// A tab that is still finding its session may have no connection yet, and one
    /// whose session is out of reach has none: the machine is asked to end the
    /// session, which is a try and no more.
    @Test(arguments: [
        TabRelayPhase.rejoining,
        .lost(.connectionLost),
        .lost(.noAnswer),
        .lost(.couldNotReach(notReached)),
        .lost(.protocolError),
        .lost(.otherVersion),
    ])
    func closingATabThatCannotTellItsSessionHasItsMachineAskedToEndIt(phase: TabRelayPhase) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: phase))

        expectClosing(
            [tabID(1)],
            on: &workspace,
            host: host,
            effects: [.endSession(tabID(1)), .endSessionNow(tabID(1), Self.session, on: .machine(Self.playground))]
        ) {
            $0.tabs = []
            $0.selectedTab = nil
        }
    }

    /// A session that is gone, never started, or another Hangar's is not asked for.
    @Test(arguments: [
        TabRelayPhase.lost(.sessionEnded),
        .lost(.unreachable),
        .lost(.replaced),
        .lost(.couldNotStart(notReached)),
    ])
    func closingATabWhoseSessionIsGoneOrAnothersAsksNothingOfTheMachine(phase: TabRelayPhase) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: phase))

        expectClosing([tabID(1)], on: &workspace, host: host, effects: [.endSession(tabID(1))]) {
            $0.tabs = []
            $0.selectedTab = nil
        }
    }

    /// A machine that cannot be worked on is not connected to: the tab closes, and
    /// its session stays there.
    @Test(arguments: [WorkspaceHost.Reason.switchedOff, .notListed])
    func closingATabWhoseMachineCannotBeWorkedOnLeavesItsSessionThere(reason: WorkspaceHost.Reason) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: .rejoining))

        expectClosing([tabID(1)], on: &workspace, host: .unavailable("Playground", reason), effects: [.endSession(tabID(1))]) {
            $0.tabs = []
            $0.selectedTab = nil
        }
    }

    /// A shell that ends on the machine closes its tab, as one on this Mac does.
    @Test func shellThatEndsOnTheMachineClosesItsTab() {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(1), .exited(code: 0, ranFor: .seconds(60))), on: &workspace, config: config, host: host, effects: [.endSession(tabID(1))]) {
            $0.tabs = []
            $0.selectedTab = nil
        }
    }

    // MARK: Tabs that move in

    /// A tab that moves between two workspaces of one machine keeps its session, and
    /// nothing is asked about Claude Code in it.
    @Test func tabThatMovesInOnAMachineIsNotAskedForItsClaudeCodeSession() {
        var workspace = makeWorkspace()
        var moving = WorkspaceTab(id: tabID(2, 4), status: .claudeCode(), relay: TabRelay(session: Self.session))

        moving.name = "Agent"

        let effects = receiveTabs([moving], in: &workspace, config: config, host: host)

        #expect(effects == [.moveSession(tabID(2, 4), to: tabID(1, 2))])
        #expect(workspace.tabs.last == moving.moved(to: tabID(1, 2)))
    }

    // MARK: Parking

    /// A tab whose machine is let go of waits as one that is finding its session,
    /// whatever it was before, and keeps what the person had seen of its program.
    @Test(arguments: [TabRelayPhase.attached, .detached, .lost(.connectionLost), .lost(.couldNotStart(notReached)), .rejoining])
    func parkedTabWaitsForItsSessionAndLetsGoOfItsConnection(phase: TabRelayPhase) {
        var workspace = makeWorkspace(TabRelay(session: Self.session, phase: phase, viewCount: 3))

        workspace.tabs[0].title = "make"
        workspace.tabs[0].status = ProgramStatus(program: "make", activity: .working)

        let effects = park(tabAt: 0, in: &workspace)

        #expect(effects == [.letGoOfSession(tabID(1))])
        #expect(workspace.tabs[0].relay == TabRelay(session: Self.session, phase: .rejoining, viewCount: 3))
        #expect(workspace.tabs[0].status == nil)
        #expect(workspace.tabs[0].title == "make")
    }

    @Test func tabThatIsNotOnTheRelayIsNotParked() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)
        let before = workspace

        #expect(park(tabAt: 0, in: &workspace).isEmpty)
        #expect(workspace == before)
    }
}
