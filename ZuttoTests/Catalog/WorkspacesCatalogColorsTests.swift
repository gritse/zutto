//
//  WorkspacesCatalogColorsTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The colors in effect, told to the agents for the tabs no view shows
/// (`WorkspacesState+CatalogColors`): this Mac's agent with its settings, a Mac's in the
/// list them alone, at every connection and whenever they change.
@MainActor
struct WorkspacesCatalogColorsTests {
    private static let mac = ListedMachineSamples.mac

    /// The colors of the appearance the app turned to reach every agent that answers,
    /// once: the same colors again tell nobody anything.
    @Test func otherColorsAreToldToEveryAgentThatAnswers() {
        var state = ListedMachineSamples.both()

        expect(.colorsApplied(.lightSample), on: &state, effects: [
            .catalog(.send(.thisMac, MachineCatalog.settings(of: state.config, colors: .lightSample))),
            .catalog(.send(Self.mac, .settings(id: MachineCatalog.settingsID, CatalogSettings(colors: .lightSample)))),
        ]) {
            $0.windowColors = .lightSample
        }

        expect(.colorsApplied(.lightSample), on: &state)
    }

    /// An agent that does not answer is told nothing now: it is told at its connection.
    @Test func agentThatDoesNotAnswerIsToldNothing() {
        var state = CatalogWindowSamples.connected()

        expect(.colorsApplied(.sample), on: &state) {
            $0.windowColors = .sample
        }
    }

    /// This Mac's agent has the colors with its settings when it answers, a Mac's in
    /// the list them alone.
    @Test func agentsThatAnswerAreToldTheColors() {
        var state = CatalogWindowSamples.connected()

        state.windowColors = .sample
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(Catalog(id: CatalogSamples.catalogID, revision: 1)))))

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 1))))

        #expect(effects.first == .catalog(.send(.thisMac, MachineCatalog.settings(of: state.config, colors: .sample))))

        var both = CatalogWindowSamples.mirrored()

        both.windowColors = .sample
        both.remotes.machines = [ListedMachineSamples.work]
        both.catalog.machines[Self.mac] = MachineCatalog(subscription: 1, asked: 1, seed: ListedMachineSamples.seed, build: .tests)
        workspacesReduce(state: &both, action: .catalog(.told(Self.mac, .snapshot(CatalogSamples.catalog(revision: 3)))))

        let answered = workspacesReduce(state: &both, action: .catalog(.replied(Self.mac, .done(id: 1, revision: 3))))

        #expect(CatalogWindowSamples.sent(answered).filter { $0.ask == CatalogRequest.settingsWord } == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(colors: .sample)),
        ])
    }

    /// A Mac in the list is not told its settings, nor colors that are not known yet.
    @Test func macWithoutColorsIsToldNoSettings() {
        var state = CatalogWindowSamples.mirrored()

        state.remotes.machines = [ListedMachineSamples.work]
        state.catalog.machines[Self.mac] = MachineCatalog(subscription: 1, asked: 1, seed: ListedMachineSamples.seed, build: .tests)
        workspacesReduce(state: &state, action: .catalog(.told(Self.mac, .snapshot(CatalogSamples.catalog(revision: 3)))))

        let answered = workspacesReduce(state: &state, action: .catalog(.replied(Self.mac, .done(id: 1, revision: 3))))

        #expect(CatalogWindowSamples.sent(answered).allSatisfy { $0.ask != CatalogRequest.settingsWord })
    }
}
