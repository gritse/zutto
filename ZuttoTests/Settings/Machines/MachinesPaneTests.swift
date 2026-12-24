//
//  MachinesPaneTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay

/// What the Machines pane shows of each machine, and what its rows change.
struct MachinesPaneTests {
    private typealias M = ListedMachineSamples

    private static let troubles: [CatalogTrouble] = [
        .notListening("x"), .noAnswer, .unreadable, .refused(status: 64, message: "x"), .connectionEnded, .noReply,
        .notReached("x"), .notInstalled, .agentNotRunning, .otherVersion, .olderVersion, .linkFailed(status: 1, said: "x"),
        .programNotFound, .tooOld, .agentNotStarted(said: "x"),
    ]

    /// Those an update of Zutto, there or here, mends.
    private static let outdated: [CatalogTrouble] = [.otherVersion, .olderVersion, .tooOld]

    private func listed(_ state: WorkspacesState) throws -> ListedMachine {
        try #require(state.machinesPane.machines.first { $0.id == M.work.id })
    }

    // MARK: How a machine stands

    @Test func connectedMachineSaysItsAgentsVersion() throws {
        var state = M.both()

        state.catalog.machines[M.mac]?.greeting = AgentGreeting(agent: 11, version: "0.1.7")

        #expect(try listed(state).standing == "Connected")
        #expect(try listed(state).dot == .connected)
        #expect(try listed(state).remark == nil)
        #expect(try listed(state).version == "0.1.7 (11)")
        #expect(try listed(state).standingWithAgent == "Connected · Agent 0.1.7 (11)")
        #expect(try listed(state).aside == .words("Agent 0.1.7 (11)"))
        #expect(try listed(state).warning == nil)
        #expect(try !listed(state).needsConnecting)

        // What an agent said is not said of one that is not reached.
        state.catalog.machines[M.mac]?.phase = .connecting

        #expect(try listed(state).standing == "Connecting…")
        #expect(try listed(state).aside == .words("Connecting…"))
        #expect(try listed(state).dot == nil)
        #expect(try listed(state).remark == nil)
        #expect(try listed(state).version == nil)
    }

    /// Before 0.1.7 an agent says its build alone, and one may say nothing.
    @Test func connectedMachineSaysWhatItsAgentSays() throws {
        var state = M.both()

        state.catalog.machines[M.mac]?.greeting = AgentGreeting(agent: 10)
        #expect(try listed(state).aside == .words("Agent build 10"))

        state.catalog.machines[M.mac]?.greeting = AgentGreeting()
        #expect(try listed(state).aside == nil)
        #expect(try listed(state).standingWithAgent == "Connected")
    }

    @Test(arguments: troubles)
    func machineThatIsNotReachedSaysWhatItsHeaderSays(trouble: CatalogTrouble) throws {
        var state = M.both()

        for (phase, standing) in [(CatalogPhase.unreachable(trouble), "Not connected"), (.reconnecting(trouble), "Not connected · trying again")] {
            state.catalog.machines[M.mac]?.phase = phase

            let listed = try listed(state)

            #expect(listed.standing == standing)
            #expect(listed.dot == .problem)
            #expect(listed.remark == (Self.outdated.contains(trouble) ? .updateNeeded : .couldNotConnect))
            #expect(listed.aside == listed.remark.map(ListedMachine.Aside.problem))
            #expect(listed.warning != nil)
            #expect(listed.warning == M.section(state)?.warning)
            #expect(listed.needsConnecting)
            #expect(listed.version == nil)
        }
    }

    /// It is connected to: the dot says so, and the text what there is to know.
    @Test func machineWhoseSessionsEndAtLogoutSaysSoWithoutButtons() throws {
        var state = M.both()

        state.catalog.machines[M.mac]?.greeting = AgentGreeting(agent: 11, version: "0.1.7", endsAtLogout: true)

        // The problem takes the version's place, and the details still have the version.
        #expect(try listed(state).version == "0.1.7 (11)")
        #expect(try listed(state).aside == .problem(.sessionsEndAtLogout))
        #expect(try listed(state).standingWithAgent == "Connected · Agent 0.1.7 (11)")
        #expect(try listed(state).warning == M.section(state)?.warning)
        #expect(try listed(state).warning != nil)
        #expect(try listed(state).dot == .connected)
        #expect(try listed(state).remark == .sessionsEndAtLogout)
        #expect(try !listed(state).needsConnecting)
    }

    @Test func machineThatIsOffIsListedAndSaysNothingElse() throws {
        var state = M.both()

        workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [.sampleMac(isEnabled: false)]))))

        #expect(try listed(state).standing == "Off")
        #expect(try listed(state).standingWithAgent == "Off")
        #expect(try listed(state).aside == nil)
        #expect(try listed(state).dot == .off)
        #expect(try listed(state).remark == nil)
        #expect(try listed(state).warning == nil)
        #expect(try listed(state).version == nil)
        #expect(try !listed(state).needsConnecting)
    }

    @Test func whatIsWrongWithTheFileIsWhatTheSidebarTells() {
        var state = M.both()

        #expect(state.machinesPane.notice == nil)

        state.remotes.problems = [.duplicateName("Work")]

        #expect(state.machinesPane.notice != nil)
        #expect(state.machinesPane.notice == state.remotesNotice)
    }

    /// What was ignored is of the file read before.
    @Test func ofAFileThatCannotBeReadOnlyThatIsSaid() {
        var state = M.both()

        state.remotes.problems = [.duplicateName("Work")]
        state.remotes.failure = "No"

        #expect(state.machinesPane.notice == RemotesNotice(failure: "No"))
    }

    @Test func iconIsSpokenWithHowTheMachineStands() throws {
        var state = M.both()

        #expect(try listed(state).spokenIcon == "Mac, connected")

        state.catalog.machines[M.mac]?.phase = .reconnecting(.noReply)
        #expect(try listed(state).spokenIcon == "Mac, not connected, trying again")

        let linux = ListedMachine(machine: .sample(isEnabled: false), header: SidebarSection(id: .machine("Playground")))

        #expect(linux.spokenIcon == "Linux, off")
    }

    /// Logging in makes no Zutto newer, and ends with the login where sessions do.
    @Test func logInIsOfferedOnlyWhereItMayHelp() {
        #expect(MachineRemark.couldNotConnect.offersLogIn)
        #expect(!MachineRemark.updateNeeded.offersLogIn)
        #expect(!MachineRemark.sessionsEndAtLogout.offersLogIn)
    }

    @Test(arguments: [
        (RemotesNotice(ignored: ["a"]), "remotes.json has 1 problem"),
        (RemotesNotice(ignored: ["a", "b", "c"]), "remotes.json has 3 problems"),
        (RemotesNotice(failure: "No", ignored: ["a"]), "remotes.json can’t be read"),
    ])
    func whatIsWrongWithTheFileIsSaidInOneLine(notice: RemotesNotice, text: String) {
        #expect(notice.shortText == text)
    }

    @Test func fileThatCouldNotBeReadIsNoEmptyOne() {
        var state = WorkspacesState()

        #expect(state.machinesPane.hasNoMachines)

        state.remotes.problems = [.unreadableEntry(position: 1, reason: .noName)]
        #expect(state.machinesPane.hasNoMachines)

        state.remotes.failure = "not JSON"
        #expect(!state.machinesPane.hasNoMachines)

        #expect(!M.both().machinesPane.hasNoMachines)
    }

    // MARK: Another order

    private static func pane(_ names: String...) -> MachinesPane {
        var state = WorkspacesState()

        state.remotes.machines = names.map { .sample(name: $0, isEnabled: false) }

        return state.machinesPane
    }

    @Test func machineGoesUpAndDownByOneAndNoFurther() {
        let pane = Self.pane("a", "b", "c")

        #expect(pane.edit(moving: "b", by: -1) == .move("b", before: "a"))
        #expect(pane.edit(moving: "b", by: 1) == .move("b", before: nil))
        #expect(pane.edit(moving: "a", by: 1) == .move("a", before: "c"))
        #expect(pane.edit(moving: "a", by: -1) == nil)
        #expect(pane.edit(moving: "c", by: 1) == nil)
        #expect(pane.edit(moving: "z", by: 1) == nil)
        #expect(pane.machines.map(\.canMoveUp) == [false, true, true])
        #expect(pane.machines.map(\.canMoveDown) == [true, true, false])
    }

    // MARK: The window

    /// Its tab would open unseen.
    @Test func logInWaitsForTheWindowInTheDock() throws {
        var state = M.both()

        state.catalog.machines[M.mac]?.phase = .unreachable(.noReply)
        #expect(try listed(state).header.logInUnavailable == nil)

        state.isWindowMinimized = true
        #expect(try listed(state).header.logInUnavailable?.contains("in the Dock") == true)
    }

    /// The login is in a tab of Zutto's own window.
    @Test func logInFromTheSettingsWindowClosesIt() {
        var state = M.both()

        workspacesReduce(state: &state, action: .machine(.machine(M.work.id), .logIn))
        #expect(state.settings.windowRequest == nil)

        state.frontWindow = .settings

        workspacesReduce(state: &state, action: .machine(.machine("gone"), .logIn))
        #expect(state.settings.windowRequest == nil)

        workspacesReduce(state: &state, action: .machine(.machine(M.work.id), .logIn))
        #expect(state.settings.windowRequest == .close)
    }
}
