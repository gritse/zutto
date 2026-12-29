//
//  RecentDirectoriesMachinesTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What becomes of a machine's recent directories when the list of machines changes.
struct RecentDirectoriesMachinesTests {
    private static let work = RecentDirectory(path: "/Users/me/work")
    private static let api = RecentDirectory(machine: "Playground", path: "/srv/api")

    /// A list with a directory on this Mac and one on "Playground".
    private static var recents: RecentDirectoriesState {
        var recents = RecentDirectoriesState()

        recents.phase = .kept
        recents.home = "/Users/me"
        recents.entries = [api, work]

        return recents
    }

    private static func listing(_ machines: [RemoteMachine]) -> RemotesState {
        RemotesState(machines: machines)
    }

    @Test func thoseOfAMachineThatWasRemovedGo() {
        var recents = Self.recents

        #expect(recents.followMachines(from: [.sample()], to: Self.listing([])) == [.save([Self.work])])
        #expect(recents.entries == [Self.work])
    }

    @Test func thoseOfAMachineThatIsSwitchedOffOrReachedElsewhereStay() {
        var recents = Self.recents

        #expect(recents.followMachines(from: [.sample()], to: Self.listing([.sample(isEnabled: false)])).isEmpty)
        #expect(recents.followMachines(from: [.sample()], to: Self.listing([.sample(destination: "elsewhere")])).isEmpty)
        #expect(recents == Self.recents)
    }

    @Test func aRenamedMachineTakesThemAlong() {
        var recents = Self.recents
        let moved = RecentDirectory(machine: "Lab", path: Self.api.path)

        #expect(recents.followMachines(from: [.sample()], to: Self.listing([.sample(name: "Lab")])) == [.save([moved, Self.work])])
        #expect(recents.entries == [moved, Self.work])
    }

    @Test func aNewMachineAtAnotherPlaceOrOfAnotherKindIsNotTheOldOne() {
        for other in [RemoteMachine.sample(name: "Lab", destination: "lab"), .sample(name: "Lab", kind: .mac)] {
            var recents = Self.recents

            #expect(recents.followMachines(from: [.sample()], to: Self.listing([other])) == [.save([Self.work])])
        }
    }

    @Test func twoNewMachinesAtOnePlaceLeaveItOpenWhichIsTheOldOne() {
        var recents = Self.recents
        let after = Self.listing([.sample(name: "Lab"), .sample(name: "Den")])

        #expect(recents.followMachines(from: [.sample()], to: after) == [.save([Self.work])])
    }

    @Test func aSlipInTheListForgetsNothing() {
        let problems: [RemoteMachineProblem] = [
            .unreadableEntry(position: 1, reason: .noDestination),
            .badDestination(machine: "Playground", .empty),
        ]

        for problem in problems {
            var recents = Self.recents
            var remotes = Self.listing([])

            remotes.problems = [problem]

            #expect(recents.followMachines(from: [.sample()], to: remotes).isEmpty)
            #expect(recents == Self.recents)
        }

        var recents = Self.recents
        var unread = Self.listing([])

        unread.failure = "no such file"

        #expect(recents.followMachines(from: [], to: unread).isEmpty)
        #expect(recents == Self.recents)
    }

    @Test func aRenameIsFollowedWhileAnotherMachineIsWrittenWrongly() {
        var recents = Self.recents
        var remotes = Self.listing([.sample(name: "Lab")])
        let moved = RecentDirectory(machine: "Lab", path: Self.api.path)

        remotes.problems = [.unreadableEntry(position: 2, reason: .noDestination)]

        #expect(recents.followMachines(from: [.sample()], to: remotes) == [.save([moved, Self.work])])
        #expect(recents.followMachines(from: remotes.machines, to: Self.listing(remotes.machines)).isEmpty)
    }

    @Test func aFieldThatIsNotKnownIsNoReasonToKeepThoseOfAMachineThatWent() {
        var recents = Self.recents
        var remotes = Self.listing([])

        remotes.problems = [.unknownField("enable", position: 1)]

        #expect(recents.followMachines(from: [.sample()], to: remotes) == [.save([Self.work])])
    }

    // MARK: In the window

    @Test func whatIsReadOfAMachineThatIsNotListedGoes() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .recentDirectories(.loaded([Self.api, Self.work], home: "/Users/me")))

        #expect(effects == [.recentDirectories(.save([Self.work]))])
        #expect(state.recentDirectories.entries == [Self.work])
    }

    @Test func theListReadAgainIsFollowed() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [.sample()]))))
        workspacesReduce(state: &state, action: .recentDirectories(.loaded([Self.api, Self.work], home: "/Users/me")))
        #expect(state.recentDirectories.entries == [Self.api, Self.work])

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: []))))

        #expect(effects.contains(.recentDirectories(.save([Self.work]))))
    }
}
