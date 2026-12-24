//
//  AgentUpdateNoticeTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay

/// The alert that machines in the list need this version of Zutto: set by a machine's
/// agent refused as older, joined by the next while open, once in a run.
struct AgentUpdateNoticeTests {
    private static let mac = RemoteMachine.sampleMac()
    private static let linux = RemoteMachine.sample(name: "build-server", destination: "build-server")

    private static func state() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.remotes.machines = [mac, linux]

        return state
    }

    private static func refuse(_ machine: RemoteMachine, _ trouble: CatalogTrouble, in state: inout WorkspacesState) {
        workspacesReduce(state: &state, action: .catalog(.unreachable(.machine(machine.id), trouble)))
    }

    @Test func anOlderMacAndAnOldLinuxMachineAreNamed() {
        var state = Self.state()

        Self.refuse(Self.mac, .olderVersion, in: &state)
        Self.refuse(Self.linux, .tooOld, in: &state)
        Self.refuse(Self.linux, .tooOld, in: &state)

        #expect(state.agentUpdateNotice?.machines == [
            AgentUpdateNotice.Machine(name: Self.mac.name, kind: .mac),
            AgentUpdateNotice.Machine(name: "build-server", kind: .linux),
        ])

        let message = state.agentUpdateNotice?.message(version: "0.1.6") ?? ""

        #expect(message.hasPrefix("This Zutto keeps split tabs and folders with each machine, and needs Zutto 0.1.6 there too.\n"))
        #expect(message.contains("• \(Self.mac.name): update Zutto there to 0.1.6 and open it once."))
        #expect(message.contains("• build-server: install zutto-session 0.1.6."))
    }

    /// This Mac's own agent, and other troubles, are no reason for it.
    @Test(arguments: [CatalogTrouble.otherVersion, .agentNotRunning, .programNotFound, .handingOver])
    func otherTroublesSayNothing(trouble: CatalogTrouble) {
        var state = Self.state()

        Self.refuse(Self.linux, trouble, in: &state)
        workspacesReduce(state: &state, action: .catalog(.unreachable(.thisMac, .olderVersion)))

        #expect(state.agentUpdateNotice == nil)
    }

    /// Held back while a machine switched on is still in its first connection, so that
    /// the one alert names every machine refused then.
    @Test func theAlertWaitsForEveryMachinesFirstAnswer() {
        var state = Self.state()

        state.catalog.machines[.machine(Self.mac.id)] = MachineCatalog(phase: .unreachable(.olderVersion))
        state.catalog.machines[.machine(Self.linux.id)] = MachineCatalog(phase: .connecting)
        Self.refuse(Self.mac, .olderVersion, in: &state)

        #expect(state.agentUpdateNotice != nil)
        #expect(state.agentUpdateNoticeToShow == nil)

        state.catalog.machines[.machine(Self.linux.id)]?.phase = .unreachable(.tooOld)
        Self.refuse(Self.linux, .tooOld, in: &state)

        #expect(state.agentUpdateNoticeToShow?.machines.map(\.name) == [Self.mac.name, "build-server"])
    }

    /// Once up, the alert stays until it is put away, also while a machine connects
    /// again, as after Reconnect.
    @Test func anAlertThatIsUpStaysWhileAMachineConnectsAgain() {
        var state = Self.state()

        state.catalog.machines[.machine(Self.mac.id)] = MachineCatalog(phase: .unreachable(.olderVersion))
        state.catalog.machines[.machine(Self.linux.id)] = MachineCatalog(phase: .ready)
        Self.refuse(Self.mac, .olderVersion, in: &state)

        #expect(state.agentUpdateNoticeToShow != nil)

        state.catalog.machines[.machine(Self.linux.id)]?.phase = .connecting
        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: true))

        #expect(state.agentUpdateNoticeToShow != nil)

        workspacesReduce(state: &state, action: .agentUpdateNoticeDismissed)

        #expect(state.agentUpdateNoticeToShow == nil)
    }

    @Test func onceInARun() {
        var state = Self.state()

        Self.refuse(Self.mac, .olderVersion, in: &state)
        workspacesReduce(state: &state, action: .agentUpdateNoticeDismissed)
        Self.refuse(Self.linux, .tooOld, in: &state)

        #expect(state.agentUpdateNotice == nil)
        #expect(state.agentUpdateNoticeWasShown)
    }
}
