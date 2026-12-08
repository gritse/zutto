//
//  WorkspacesEndingEverythingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// "End All Sessions and Quit" in the window, up to the agent's answer
/// (`WorkspacesState+EndingEverything`): the holders left behind looked for, one
/// question about this Mac's tabs alone, the agent's `end` of every session; a no or
/// a check answered while another question is open leaves everything as it was.
struct WorkspacesEndingEverythingTests {
    private typealias Samples = EndingEverythingSamples

    @Test func theCommandLooksForWhatOlderHangarsLeftBesidesThisMacsSessions() {
        var state = Samples.window()

        #expect(AppCommand.endEverything.isEnabled(in: state))
        #expect(state.showsEndEverythingCommand)

        expect(command: .endEverything, on: &state, effects: [.daemon(.findLeftovers(besides: [CatalogSamples.session.socket]))]) {
            $0.endingEverything = .findingLeftovers
        }
    }

    @Test func withoutThisMacsAgentReadyTheCommandDoesNothing() {
        var state = CatalogWindowSamples.connected()

        #expect(!AppCommand.endEverything.isEnabled(in: state))
        #expect(workspacesReduce(state: &state, action: .endEverythingRequested).isEmpty)
        #expect(state.endingEverything == nil)
        #expect(!WorkspacesState().showsEndEverythingCommand)
    }

    /// Only this Mac's tabs are asked about; the machines in use in the list are
    /// named, Linux too.
    @Test func theQuestionCountsOnlyThisMacsTabs() {
        var state = Samples.window()

        workspacesReduce(state: &state, action: .endEverythingRequested)

        let effects = workspacesReduce(state: &state, action: .daemon(.leftoversFound([Samples.left])))

        #expect(effects == [.closing(.checkRunningProcesses(Samples.target, tabs: [tabID(1, 1)], unseen: [tabID(1, 1)]))])
        #expect(state.endingEverything == .asking(leftovers: [Samples.left]))
    }

    /// A check answered while another question is open is dropped, and the command
    /// can be chosen again.
    @Test func aCheckThatIsDroppedEndsTheEnding() {
        var state = Samples.window()

        workspacesReduce(state: &state, action: .endEverythingRequested)
        workspacesReduce(state: &state, action: .daemon(.leftoversFound([])))
        state.closing.confirmation = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["top"])
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .everything(otherMachines: [], leftovers: 0), processNames: [])))

        #expect(state.endingEverything == nil)
    }

    @Test func aYesAsksThisMacsAgentToEndEverySession() {
        var state = Samples.asked()

        let effects = workspacesReduce(state: &state, action: .closing(.confirmedWithLeftovers))

        #expect(effects == [.catalog(.send(.thisMac, .end(id: 2, all: true)))])
        #expect(state.endingEverything == .endingSessions(request: 2, leftovers: [Samples.left]))
        #expect(state.catalog.machines[.thisMac]?.pending[2] == .end(id: 2, all: true))
        #expect(state.catalogNote == .endingEverything)
        #expect(!state.closing.isQuitting)
    }

    @Test func aYesWithoutTheBoxLeavesWhatOlderHangarsLeft() {
        #expect(Samples.ending(alsoLeftovers: false).endingEverything == .endingSessions(request: 2, leftovers: []))
    }

    @Test func aNoLeavesEverythingAsItWas() {
        var state = Samples.asked()
        let effects = workspacesReduce(state: &state, action: .closing(.cancelled))

        #expect(effects.isEmpty)
        #expect(state == Samples.window())
    }

    /// Once the person said yes, nothing new is asked of this Mac's catalog: no
    /// workspace, no tab, no Start Again.
    @Test func nothingNewIsAskedOfThisMacOnceItIsBeingEnded() {
        var state = Samples.ending()
        let before = state

        workspacesReduce(state: &state, action: .tabs(.newTab, in: 1))

        #expect(state.catalog.machines[.thisMac]?.pending == before.catalog.machines[.thisMac]?.pending)
        #expect(!state.mayAskForSessions(on: .thisMac))
        #expect(state.mayAskForSessions(on: .mac("Work")))
    }
}
