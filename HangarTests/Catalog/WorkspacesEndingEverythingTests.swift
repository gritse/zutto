//
//  WorkspacesEndingEverythingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// "End All Sessions and Quit" in the window (`WorkspacesState+EndingEverything`):
/// the holders left behind looked for, one question about this Mac's tabs alone, the
/// agent's `end` of every session, then the agent let go of, what is left ended, and
/// the quit; a no, a refusal or an agent given up leaves everything as it was.
struct WorkspacesEndingEverythingTests {
    private static let left = HolderProcess(pid: 77, socket: "/t/old", started: 1, executable: "/x/Hangar Agent")
    private static let target = CloseTarget.everything(otherMacs: ["Work"], leftovers: 1)

    /// This Mac's catalog mirrored, and a Mac in the list with a workspace of its own.
    private static func window() -> WorkspacesState {
        var state = CatalogWindowSamples.mirrored()

        state.catalog.machines[.mac("Work")] = MachineCatalog()
        state.workspaces.append(Workspace.sample(id: 9, tabs: [1], selected: 1, machine: "Work"))

        return state
    }

    /// The window once the question is up.
    private static func asked() -> WorkspacesState {
        var state = window()

        workspacesReduce(state: &state, action: .endEverythingRequested)
        workspacesReduce(state: &state, action: .daemon(.leftoversFound([left])))
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: target, processNames: ["top"])))

        return state
    }

    /// The window once the person said yes, the request to the agent being 2.
    private static func ending(alsoLeftovers: Bool = true) -> WorkspacesState {
        var state = asked()

        workspacesReduce(state: &state, action: .closing(alsoLeftovers ? .confirmedWithLeftovers : .confirmed))

        return state
    }

    @Test func theCommandLooksForWhatOlderHangarsLeftBesidesThisMacsSessions() {
        var state = Self.window()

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

    /// Only this Mac's tabs are asked about; the other Macs are named.
    @Test func theQuestionCountsOnlyThisMacsTabs() {
        var state = Self.window()

        workspacesReduce(state: &state, action: .endEverythingRequested)

        let effects = workspacesReduce(state: &state, action: .daemon(.leftoversFound([Self.left])))

        #expect(effects == [.closing(.checkRunningProcesses(Self.target, tabs: [tabID(1, 1)], unseen: [tabID(1, 1)]))])
        #expect(state.endingEverything == .asking(leftovers: [Self.left]))
    }

    @Test func aYesAsksThisMacsAgentToEndEverySession() {
        var state = Self.asked()

        let effects = workspacesReduce(state: &state, action: .closing(.confirmedWithLeftovers))

        #expect(effects == [.catalog(.send(.thisMac, .end(id: 2, all: true)))])
        #expect(state.endingEverything == .endingSessions(request: 2, leftovers: [Self.left]))
        #expect(state.catalog.machines[.thisMac]?.pending[2] == .end(id: 2, all: true))
        #expect(!state.closing.isQuitting)
    }

    @Test func aYesWithoutTheBoxLeavesWhatOlderHangarsLeft() {
        #expect(Self.ending(alsoLeftovers: false).endingEverything == .endingSessions(request: 2, leftovers: []))
    }

    @Test func aNoLeavesEverythingAsItWas() {
        var state = Self.asked()
        let effects = workspacesReduce(state: &state, action: .closing(.cancelled))

        #expect(effects.isEmpty)
        #expect(state == Self.window())
    }

    /// Once every holder is gone the agent answers: it is let go of first, so that
    /// the window does not start it again, then the rest is ended.
    @Test func theAgentsAnswerLetsGoOfItAndEndsTheRest() {
        var state = Self.ending()

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 2, revision: 4))))

        #expect(Array(effects.suffix(2)) == [.catalog(.disconnect(.thisMac)), .daemon(.endEverything(leftovers: [Self.left]))])
        #expect(state.endingEverything == .endingTheRest)
    }

    @Test func aRefusalEndsTheEndingAndQuitsNothing() {
        var state = Self.ending()

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .refused(id: 2, "end"))))

        #expect(!effects.contains(.daemon(.endEverything(leftovers: [Self.left]))))
        #expect(state.endingEverything == nil)
    }

    /// An agent that hands over answers 76, which the handler does not report: the
    /// `end` stays on the list, and is asked again of the next agent with its id.
    @Test func theEndIsAskedAgainOfTheNextAgentAfterAHandOver() {
        var state = Self.ending()

        let effects = workspacesReduce(state: &state, action: .catalog(.connected(.thisMac, seed: CatalogWindowSamples.seed, build: .tests)))

        #expect(CatalogWindowSamples.sent(effects).contains(.end(id: 2, all: true)))
        #expect(state.endingEverything == .endingSessions(request: 2, leftovers: [Self.left]))
    }

    /// An agent given up drops what was asked of it: nothing more is ended.
    @Test func anAgentGivenUpEndsTheEnding() {
        var state = Self.ending()

        workspacesReduce(state: &state, action: .catalog(.unreachable(.thisMac, .agentNotRunning)))

        #expect(state.endingEverything == nil)
    }

    /// Once nothing of the agent's runs, the app quits, and the question about quitting
    /// is not asked; quitting lets go of every Mac and their connections.
    @Test func onceEverythingEndedTheAppQuitsWithoutAQuestion() {
        var state = Self.ending()

        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 2, revision: 4))))

        let effects = workspacesReduce(state: &state, action: .daemon(.everythingEnded))

        #expect(effects == [.closing(.quit)])
        #expect(state.closing.isQuitting)
        #expect(state.endingEverything == nil)
        #expect(workspacesReduce(state: &state, action: .closing(.quitRequested(isSystemShutdown: false))) == [.closing(.answerQuit(true))])

        let quitting = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(quitting.contains(.remotes(.disconnectAll)))
        #expect(quitting.contains(.catalog(.disconnect(.mac("Work")))))
    }
}
