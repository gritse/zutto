//
//  WorkspacesCatalogColorsTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The colors in effect, told to the agents for the tabs no view shows
/// (`WorkspacesState+CatalogColors`): this Mac's agent with its settings, a machine's in
/// the list them alone, at every connection and whenever they change. A Linux machine
/// is also told how its shells start, when it connects and when that setting changes.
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

    /// Whichever Zutto told a Linux machine last how its shells start wins there, so
    /// this Mac says it only when it has something to say: a change of the colors
    /// alone, as the appearance going from light to dark and back, tells the machine
    /// the colors and nothing else, and what another Mac chose there stays.
    @Test func changeOfTheColorsAloneDoesNotTellALinuxMachineHowItsShellsStart() {
        var linux = Self.withALinuxMachine()

        expect(.colorsApplied(.lightSample), on: &linux, effects: [
            .catalog(.send(.thisMac, MachineCatalog.settings(of: linux.config, colors: .lightSample))),
            .catalog(.send(Self.mac, .settings(id: MachineCatalog.settingsID, CatalogSettings(colors: .lightSample)))),
        ]) {
            $0.windowColors = .lightSample
        }

        expect(.colorsApplied(.sample), on: &linux, effects: [
            .catalog(.send(.thisMac, MachineCatalog.settings(of: linux.config, colors: .sample))),
            .catalog(.send(Self.mac, .settings(id: MachineCatalog.settingsID, CatalogSettings(colors: .sample)))),
        ]) {
            $0.windowColors = .sample
        }
    }

    /// A Linux machine has no Zutto of its own, so this Mac's says whether its shells
    /// read the script that names their tabs when the config changes that setting,
    /// and says that alone. A Mac in the list is told nothing then: its own Zutto says.
    @Test func linuxMachineIsToldHowItsShellsStartWhenTheConfigChangesItAndAMacIsNot() {
        var linux = Self.withALinuxMachine()

        linux.windowColors = .lightSample

        let none = Config(values: ["shell-integration": ["none"]])
        let changed = workspacesReduce(state: &linux, action: .config(.loaded(none)))

        #expect(CatalogWindowSamples.sent(changed) == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, colors: .lightSample, shellIntegration: "none", restorePrograms: [])),
            .settings(id: MachineCatalog.settingsID, CatalogSettings(shellIntegration: "none")),
        ])

        // A change of the config that is not about the setting says nothing of it.
        let other = Config(values: ["shell-integration": ["none"], "font-size": ["15"]])
        let unrelated = workspacesReduce(state: &linux, action: .config(.loaded(other)))

        let saidAgain = CatalogWindowSamples.sent(unrelated).filter { $0.settings?.shellIntegration != nil }

        #expect(saidAgain.isEmpty)

        var mac = ListedMachineSamples.both()

        mac.windowColors = .lightSample

        let unchanged = workspacesReduce(state: &mac, action: .config(.loaded(none)))

        #expect(CatalogWindowSamples.sent(unchanged) == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, colors: .lightSample, shellIntegration: "none", restorePrograms: [])),
        ])
    }

    /// A Linux machine whose agent answers from now on, as it does when it connects,
    /// is told how its shells start at once, also before any colors are known.
    @Test func linuxMachineIsToldHowItsShellsStartWhenItsAgentAnswers() {
        var state = CatalogWindowSamples.mirrored()

        state.remotes.machines = [RemoteMachine.sample(name: ListedMachineSamples.work.name)]
        state.catalog.machines[Self.mac] = MachineCatalog(subscription: 1, asked: 1, seed: ListedMachineSamples.seed, build: .tests)
        workspacesReduce(state: &state, action: .catalog(.told(Self.mac, .snapshot(CatalogSamples.catalog(revision: 3)))))

        let answered = workspacesReduce(state: &state, action: .catalog(.replied(Self.mac, .done(id: 1, revision: 3))))

        #expect(CatalogWindowSamples.sent(answered).filter { $0.ask == CatalogRequest.settingsWord } == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(shellIntegration: "detect", restorePrograms: [])),
        ])
    }

    // MARK: The programs that come back with their tabs

    private static let listed = Config(values: ["tab-restore-programs": ["lazygit, btop"]])

    /// This Mac's agent is told the list with its other settings, when it answers and
    /// when the config changes the list, an empty one as one.
    @Test func thisMacsAgentIsToldThePrograms() {
        var state = CatalogWindowSamples.mirrored()

        state.windowColors = .lightSample

        let changed = workspacesReduce(state: &state, action: .config(.loaded(Self.listed)))

        #expect(CatalogWindowSamples.sent(changed) == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, colors: .lightSample, shellIntegration: "detect", restorePrograms: ["lazygit", "btop"])),
        ])

        // The same list again, in a config that changed otherwise, tells nothing.
        let other = Config(values: ["tab-restore-programs": ["lazygit,btop"], "font-size": ["15"]])

        #expect(CatalogWindowSamples.sent(workspacesReduce(state: &state, action: .config(.loaded(other)))).isEmpty)

        let emptied = workspacesReduce(state: &state, action: .config(.loaded(Config())))

        #expect(CatalogWindowSamples.sent(emptied).map(\.settings?.restorePrograms) == [[]])
        #expect(MachineCatalog.settings(of: Self.listed, colors: nil).settings?.restorePrograms == ["lazygit", "btop"])
    }

    /// A config that is there and could not be read says nothing: the window keeps
    /// the settings it had and tells no agent anything, where the defaults would
    /// empty the list an agent keeps, and an agent that answers meanwhile is told the
    /// colors alone. Once the config is read again, the agents are told what it says,
    /// changed or not.
    @Test func aConfigThatCouldNotBeReadTellsNoAgentItsDefaults() {
        var state = CatalogWindowSamples.mirrored()

        state.windowColors = .lightSample
        workspacesReduce(state: &state, action: .config(.loaded(Self.listed)))

        let unread = workspacesReduce(state: &state, action: .config(.loaded(.unread)))

        #expect(CatalogWindowSamples.sent(unread).isEmpty)
        #expect(unread == [.config(.apply(state.config))])
        #expect(state.config.restoredPrograms == ["lazygit", "btop"])
        #expect(state.config.couldNotBeRead)
        #expect(MachineCatalog.settings(of: state.config, colors: .lightSample).settings == CatalogSettings(colors: .lightSample))
        #expect(MachineCatalog.settings(ofLinuxMachineWith: state.config, colors: nil).settings == CatalogSettings())

        let readAgain = workspacesReduce(state: &state, action: .config(.loaded(Self.listed)))

        #expect(!state.config.couldNotBeRead)
        #expect(CatalogWindowSamples.sent(readAgain) == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, colors: .lightSample, shellIntegration: "detect", restorePrograms: ["lazygit", "btop"])),
        ])
    }

    /// The same at a launch whose first read fails: this Mac's agent, as it answers, is
    /// told no setting of a config nobody read.
    @Test func anAgentThatAnswersBeforeTheConfigCouldBeReadIsToldNoSettingOfIt() {
        var state = CatalogWindowSamples.connected()

        state.windowColors = .sample
        workspacesReduce(state: &state, action: .config(.loaded(.unread)))
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(Catalog(id: CatalogSamples.catalogID, revision: 1)))))

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 1))))

        #expect(CatalogWindowSamples.sent(effects).filter { $0.ask == CatalogRequest.settingsWord } == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(colors: .sample)),
        ])

        // A Linux machine is told the list again with the read that follows.
        var linux = Self.withALinuxMachine()

        workspacesReduce(state: &linux, action: .config(.loaded(Self.listed)))
        workspacesReduce(state: &linux, action: .config(.loaded(.unread)))

        let told = CatalogWindowSamples.sent(workspacesReduce(state: &linux, action: .config(.loaded(Self.listed))))

        #expect(told.contains { $0.settings?.restorePrograms == ["lazygit", "btop"] && $0.settings?.resumeClaude == nil })
    }

    /// A Linux machine has no Zutto of its own, so it is told the list as it connects,
    /// with how its shells start.
    @Test func aLinuxMachineIsToldTheProgramsAsItConnects() {
        var state = CatalogWindowSamples.mirrored()

        state.config = Self.listed
        state.remotes.machines = [RemoteMachine.sample(name: ListedMachineSamples.work.name)]
        state.catalog.machines[Self.mac] = MachineCatalog(subscription: 1, asked: 1, seed: ListedMachineSamples.seed, build: .tests)
        workspacesReduce(state: &state, action: .catalog(.told(Self.mac, .snapshot(CatalogSamples.catalog(revision: 3)))))

        let answered = workspacesReduce(state: &state, action: .catalog(.replied(Self.mac, .done(id: 1, revision: 3))))

        #expect(CatalogWindowSamples.sent(answered).filter { $0.ask == CatalogRequest.settingsWord } == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(shellIntegration: "detect", restorePrograms: ["lazygit", "btop"])),
        ])
    }

    /// When the config changes the list, a Linux machine is told the list alone, and
    /// an empty one as one: whichever Zutto told last wins there, so nothing else is
    /// said again with it.
    @Test func aChangedListTellsLinuxMachinesThatAlone() {
        var linux = Self.withALinuxMachine()

        linux.windowColors = .lightSample

        let changed = workspacesReduce(state: &linux, action: .config(.loaded(Self.listed)))

        #expect(CatalogWindowSamples.sent(changed) == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, colors: .lightSample, shellIntegration: "detect", restorePrograms: ["lazygit", "btop"])),
            .settings(id: MachineCatalog.settingsID, CatalogSettings(restorePrograms: ["lazygit", "btop"])),
        ])

        let emptied = workspacesReduce(state: &linux, action: .config(.loaded(Config())))

        #expect(CatalogWindowSamples.sent(emptied).last == .settings(id: MachineCatalog.settingsID, CatalogSettings(restorePrograms: [])))
    }

    /// A change of the shell integration alone says nothing of the programs to a Linux
    /// machine, and a change of the colors neither: it would undo another Mac's list.
    @Test func aChangeOfShellIntegrationDoesNotTellThePrograms() {
        var linux = Self.withALinuxMachine()

        linux.config = Self.listed

        let none = Config(values: ["tab-restore-programs": ["lazygit, btop"], "shell-integration": ["none"]])
        let changed = workspacesReduce(state: &linux, action: .config(.loaded(none)))

        #expect(CatalogWindowSamples.sent(changed).last == .settings(id: MachineCatalog.settingsID, CatalogSettings(shellIntegration: "none")))

        let recolored = workspacesReduce(state: &linux, action: .colorsApplied(.lightSample))

        #expect(CatalogWindowSamples.sent(recolored).last == .settings(id: MachineCatalog.settingsID, CatalogSettings(colors: .lightSample)))
    }

    /// A Mac in the list follows its own Zutto's config: it is told the colors alone,
    /// as it connects and when this Mac's list changes.
    @Test func aMacInTheListIsNotToldThePrograms() {
        var mac = ListedMachineSamples.both()

        mac.windowColors = .lightSample

        let changed = workspacesReduce(state: &mac, action: .config(.loaded(Self.listed)))

        #expect(CatalogWindowSamples.sent(changed) == [
            .settings(id: MachineCatalog.settingsID, CatalogSettings(resumeClaude: true, colors: .lightSample, shellIntegration: "detect", restorePrograms: ["lazygit", "btop"])),
        ])

        #expect(mac.tellSettings(toMachine: Self.mac) == [.catalog(.send(Self.mac, MachineCatalog.settings(colors: .lightSample)))])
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
