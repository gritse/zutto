//
//  RemotesReducerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What the window knows of the remote machines after the list was read, or could not be.
struct RemotesReducerTests {
    private let playground = RemoteMachine.sample(name: "Playground")
    private let buildBox = RemoteMachine.sample(name: "Build box", destination: "ci@build.example.com", isEnabled: false)

    @Test func machinesThatWereReadReplaceTheOnesKnownBefore() {
        var remotes = RemotesState(machines: [playground])

        remotesReduce(remotes: &remotes, action: .loaded([buildBox, playground]))

        #expect(remotes == RemotesState(machines: [buildBox, playground]))
    }

    @Test func listThatWasReadWithNothingInItTakesTheMachinesAway() {
        var remotes = RemotesState(machines: [playground])

        remotesReduce(remotes: &remotes, action: .loaded([]))

        #expect(remotes == RemotesState())
    }

    @Test func listThatCouldNotBeReadKeepsTheMachinesAndSaysWhy() {
        var remotes = RemotesState(machines: [playground])

        remotesReduce(remotes: &remotes, action: .loadFailed(message: "not JSON"))

        #expect(remotes == RemotesState(machines: [playground], failure: "not JSON"))
    }

    @Test func listThatIsReadAfterAFailureIsNoFailureAnyMore() {
        var remotes = RemotesState(machines: [playground], failure: "not JSON")

        remotesReduce(remotes: &remotes, action: .loaded([buildBox]))

        #expect(remotes == RemotesState(machines: [buildBox]))
    }

    @Test func machineThatIsSwitchedOffIsKnownAndNotShown() {
        let remotes = RemotesState(machines: [buildBox, playground])

        #expect(remotes.shownMachines == [playground])
    }
}
