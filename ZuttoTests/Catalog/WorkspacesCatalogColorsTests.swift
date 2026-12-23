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

    // MARK: How a Linux machine's shells start

    /// The state of `ListedMachineSamples.both()`, the machine in the list being a
    /// Linux machine there.
    private static func withALinuxMachine() -> WorkspacesState {
        var state = ListedMachineSamples.both()

        state.remotes.machines = [RemoteMachine.sample(name: ListedMachineSamples.work.name)]

        return state
    }

    /// A Linux machine has no Zutto of its own, so this Mac's says whether its shells
    /// read the script that names their tabs: with the colors when they change, and
    /// when the config changes the setting. A Mac in the list is told the colors alone.
    @Test func linuxMachineIsToldHowItsShellsStartWithTheColorsAndAMacIsNot() {
        var linux = Self.withALinuxMachine()

        expect(.colorsApplied(.lightSample), on: &linux, effects: [
            .catalog(.send(.thisMac, MachineCatalog.settings(of: linux.config, colors: .lightSample))),
            .catalog(.send(Self.mac, .settings(id: MachineCatalog.settingsID, CatalogSettings(colors: .lightSample, shellIntegration: "detect")))),
        ]) {
            $0.windowColors = .lightSample
        }

        let none = Config(values: ["shell-integration": ["none"]])
        let changed = workspacesReduce(state: &linux, action: .config(.loaded(none)))

        #expect(CatalogWindowSamples.sent(changed) == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, colors: .lightSample, shellIntegration: "none")),
            .settings(id: MachineCatalog.settingsID, CatalogSettings(colors: .lightSample, shellIntegration: "none")),
        ])

        var mac = ListedMachineSamples.both()

        mac.windowColors = .lightSample

        let unchanged = workspacesReduce(state: &mac, action: .config(.loaded(none)))

        #expect(CatalogWindowSamples.sent(unchanged) == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, colors: .lightSample, shellIntegration: "none")),
        ])
    }

    /// A Linux machine whose agent answers is told how its shells start at once, also
    /// before any colors are known.
    @Test func linuxMachineIsToldHowItsShellsStartWhenItsAgentAnswers() {
        var state = CatalogWindowSamples.mirrored()

        state.remotes.machines = [RemoteMachine.sample(name: ListedMachineSamples.work.name)]
        state.catalog.machines[Self.mac] = MachineCatalog(subscription: 1, asked: 1, seed: ListedMachineSamples.seed, build: .tests)
        workspacesReduce(state: &state, action: .catalog(.told(Self.mac, .snapshot(CatalogSamples.catalog(revision: 3)))))

        let answered = workspacesReduce(state: &state, action: .catalog(.replied(Self.mac, .done(id: 1, revision: 3))))

        #expect(CatalogWindowSamples.sent(answered).filter { $0.ask == CatalogRequest.settingsWord } == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(shellIntegration: "detect")),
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
