//
//  RemotesQuestionTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay

/// The question before a change of the list of machines that ends a machine's sessions, or
/// takes its entry out: which changes ask, where, what it says, and what answers it.
struct RemotesQuestionTests {
    private typealias M = ListedMachineSamples

    private static let disable = RemotesEdit.change("Work", MachineChange(isEnabled: false))
    private static let rename = RemotesEdit.change("Work", MachineChange(name: "Other"))
    private static let ending: [RemotesEdit] = [
        disable, rename, .remove("Work"),
        .change("Work", MachineChange(destination: RemoteMachine.sample().destination)),
        .change("Work", MachineChange(kind: .linux)),
    ]

    /// A window with a machine that is connected.
    private func window(endsAtLogout: Bool = true, phase: CatalogPhase = .ready, front: FrontWindow = .own) -> WorkspacesState {
        var state = M.both()

        state.catalog.machines[M.mac]?.greeting = AgentGreeting(endsAtLogout: endsAtLogout)
        state.catalog.machines[M.mac]?.phase = phase
        state.frontWindow = front

        return state
    }

    // MARK: When it asks

    @Test(arguments: ending)
    func changeThatEndsTheSessionsAsksFirst(edit: RemotesEdit) {
        var state = window()

        #expect(workspacesReduce(state: &state, action: .remotes(.changed(edit))).isEmpty)
        #expect(state.remotes.question == RemotesQuestion(edit: edit, machine: M.work, endsAtLogout: true, isInSettings: true))
        #expect(workspacesReduce(state: &state, action: .remotes(.changeConfirmed)) == [.remotes(.write(edit))])
        #expect(state.remotes.question == nil)
    }

    @Test func disableOnTheHeaderAsksToo() {
        var state = window()

        #expect(workspacesReduce(state: &state, action: .machine(.machine("Work"), .disable)).isEmpty)
        #expect(state.remotes.question?.edit == Self.disable)
    }

    /// What the agent said last counts, whether it is connected to or not.
    @Test(arguments: [CatalogPhase.connecting, .reconnecting(.noReply), .unreachable(.noReply)])
    func machineThatIsNotConnectedNowAsksToo(phase: CatalogPhase) {
        for edit in Self.ending {
            var state = window(phase: phase)

            #expect(workspacesReduce(state: &state, action: .remotes(.changed(edit))).isEmpty)
            #expect(state.remotes.question?.endsAtLogout == true)
        }
    }

    @Test func machineAsksRightAfterReconnect() {
        var state = window()

        workspacesReduce(state: &state, action: .machine(.machine("Work"), .reconnect))
        #expect(state.catalog.machines[M.mac]?.phase == .connecting)

        #expect(workspacesReduce(state: &state, action: .machine(.machine("Work"), .disable)).isEmpty)
        #expect(state.remotes.question?.edit == Self.disable)
    }

    /// Only Remove asks for a machine whose sessions run on, or whose agent has not spoken.
    @Test(arguments: [AgentGreeting(endsAtLogout: false), nil])
    func otherMachinesAreChangedWithoutAQuestion(greeting: AgentGreeting?) {
        for edit in Self.ending {
            var state = window()

            state.catalog.machines[M.mac]?.greeting = greeting

            let effects = workspacesReduce(state: &state, action: .remotes(.changed(edit)))

            if case .remove = edit {
                #expect(effects.isEmpty)
                #expect(state.remotes.question?.endsAtLogout == greeting?.endsAtLogout)
            } else {
                #expect(effects == [.remotes(.write(edit))])
                #expect(state.remotes.question == nil)
            }
        }
    }

    /// Off, nothing is known of it any more: what its agent said went with its catalog.
    @Test func machineThatIsOffIsChangedWithoutAQuestion() {
        var state = window()

        workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [.sampleMac(isEnabled: false)]))))

        #expect(workspacesReduce(state: &state, action: .remotes(.changed(Self.rename))) == [.remotes(.write(Self.rename))])
        #expect(state.header(of: .sampleMac(isEnabled: false)).endsAtLogout == nil)
    }

    @Test func changeThatEndsNoConnectionDoesNotAsk() {
        for edit in [RemotesEdit.add(.sample()), .move("Work", before: nil), .change("Work", MachineChange(isEnabled: true))] {
            var state = window()

            #expect(workspacesReduce(state: &state, action: .remotes(.changed(edit))) == [.remotes(.write(edit))])
        }
    }

    /// The details' checkbox is saved with the other fields.
    @Test func savingWithTheCheckboxClearedAsksFirst() throws {
        var state = window()
        var draft = state.machinesPane.draft(of: M.work)

        draft.isEnabled = false

        #expect(workspacesReduce(state: &state, action: .remotes(.changed(try #require(draft.edit)))).isEmpty)
        #expect(state.remotes.question?.edit == Self.disable)
        #expect(state.remotes.question?.confirmTitle == "Disable")
    }

    // MARK: The answer

    @Test func noChangesNothing() {
        var state = window()

        workspacesReduce(state: &state, action: .remotes(.changed(Self.disable)))

        #expect(workspacesReduce(state: &state, action: .remotes(.changeDeclined)).isEmpty)
        #expect(state.remotes.question == nil)
        #expect(state.remotes.machines == [M.work])
        #expect(workspacesReduce(state: &state, action: .remotes(.changeConfirmed)).isEmpty)
    }

    @Test func questionGoesWithItsMachine() {
        for machines in [[], [RemoteMachine.sampleMac(destination: "elsewhere")]] {
            var state = window()

            workspacesReduce(state: &state, action: .remotes(.changed(Self.disable)))
            workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [M.work]))))
            #expect(state.remotes.question != nil)

            workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: machines))))
            #expect(state.remotes.question == nil)
        }
    }

    /// Asked while nothing was known of the sessions, it would say too little.
    @Test func questionThatDoesNotSayThatTheSessionsEndIsTakenBack() {
        var state = window(phase: .connecting)

        state.catalog.machines[M.mac]?.greeting = nil

        workspacesReduce(state: &state, action: .remotes(.changed(.remove("Work"))))
        #expect(state.remotes.question != nil)
        #expect(state.remotes.question?.endsAtLogout == nil)

        workspacesReduce(state: &state, action: .catalog(.connected(M.mac, seed: M.seed, build: .tests, greeting: AgentGreeting(endsAtLogout: true))))
        workspacesReduce(state: &state, action: .catalog(.replied(M.mac, .done(id: 2, revision: 3))))

        #expect(state.catalog.machines[M.mac]?.phase == .ready)
        #expect(state.remotes.question == nil)
    }

    // MARK: Where it is asked

    /// The pane's changes ask in the settings, and the question goes with the pane.
    @Test func questionOfThePaneIsInTheSettings() {
        var state = window(front: .settings)

        workspacesReduce(state: &state, action: .remotes(.changed(Self.disable)))

        #expect(state.settingsRemotesQuestion != nil)
        #expect(state.ownRemotesQuestion == nil)

        workspacesReduce(state: &state, action: .settings(.paneLeft))
        #expect(state.remotes.question == nil)
    }

    /// The settings may be in front on a pane that would not show it.
    @Test(arguments: [FrontWindow.own, .settings, .other])
    func questionOfTheHeaderIsInZuttosOwnWindow(front: FrontWindow) {
        var state = window(front: front)

        workspacesReduce(state: &state, action: .machine(.machine("Work"), .disable))

        #expect(state.ownRemotesQuestion != nil)
        #expect(state.settingsRemotesQuestion == nil)

        workspacesReduce(state: &state, action: .settings(.paneLeft))
        #expect(state.ownRemotesQuestion != nil)
    }

    /// Two questions at once would hide one.
    @Test func questionWaitsForWhatElseTheWindowAsks() {
        var state = window()

        workspacesReduce(state: &state, action: .machine(.machine("Work"), .disable))
        state.closing.confirmation = CloseConfirmation(target: .workspace(1), processNames: ["top"])

        #expect(state.ownRemotesQuestion == nil)

        state.closing.confirmation = nil

        #expect(state.ownRemotesQuestion != nil)
    }

    /// What would not be read back as written is not asked about either.
    @Test func changeThatIsNotValidIsNotAskedAbout() {
        var state = window()

        #expect(workspacesReduce(state: &state, action: .remotes(.changed(.change("Work", MachineChange(name: " a"))))).isEmpty)
        #expect(state.remotes.question == nil)
    }

    // MARK: What it says

    private func question(_ edit: RemotesEdit, endsAtLogout: Bool?, isEnabled: Bool = true) -> RemotesQuestion {
        RemotesQuestion(edit: edit, machine: .sampleMac(isEnabled: isEnabled), endsAtLogout: endsAtLogout, isInSettings: false)
    }

    @Test func questionSaysWhatBecomesOfTheSessions() {
        #expect(question(Self.disable, endsAtLogout: true).title == "Disable “Work”?")
        #expect(question(Self.disable, endsAtLogout: true).confirmTitle == "Disable")
        #expect(question(Self.rename, endsAtLogout: true).title == "Change “Work”?")
        #expect(question(Self.rename, endsAtLogout: true).confirmTitle == "Save")

        // Clearing the checkbox and something else is more than Disable.
        let both = question(.change("Work", MachineChange(kind: .linux, isEnabled: false)), endsAtLogout: true)

        #expect(both.title == "Change “Work”?")
        #expect(both.confirmTitle == "Save")
        #expect(both.message == question(Self.disable, endsAtLogout: true).message)

        #expect(question(.remove("Work"), endsAtLogout: false).confirmTitle == "Remove")

        for edit in Self.ending {
            #expect(question(edit, endsAtLogout: true).message.contains("Its sessions will end"))
            #expect(!question(edit, endsAtLogout: true).message.contains("keep running"))
        }

        let entry = "Its entry is taken out of remotes.json, with everything written in it."

        #expect(question(.remove("Work"), endsAtLogout: false).message == entry + " Its sessions keep running. To only hide it, disable it instead.")
        #expect(question(.remove("Work"), endsAtLogout: nil).message == entry + " To only hide it, disable it instead.")
        #expect(question(.remove("Work"), endsAtLogout: nil, isEnabled: false).message == entry)
    }

    @Test func rowSaysWhatBecomesOfTheSessions() throws {
        let ends = try #require(window().machinesPane.machines.first)
        let stay = try #require(window(endsAtLogout: false).machinesPane.machines.first)

        #expect(ends.checkboxHelp.contains("Its sessions end if"))
        #expect(stay.checkboxHelp.contains("Its sessions keep running."))
        #expect(!ends.checkboxHelp.contains("keep running"))

        var silent = window()

        silent.catalog.machines[M.mac]?.greeting = nil

        #expect(silent.machinesPane.machines.first?.checkboxHelp == "When off, Zutto doesn’t connect to it, and its group leaves the sidebar.")
    }
}
