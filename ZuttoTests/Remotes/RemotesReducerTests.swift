//
//  RemotesReducerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the window knows of the remote machines after the list was read, or could not
/// be, and which machines it is told came and went.
struct RemotesReducerTests {
    private let playground = RemoteMachine.sample(name: "Playground")
    private let attic = RemoteMachine.sample(name: "Attic", destination: "attic")
    private let buildBox = RemoteMachine.sample(name: "Build box", destination: "ci@build.example.com", isEnabled: false)

    /// What a read of these machines does to the state, as the reducer returns it.
    private func read(
        _ machines: [RemoteMachine],
        into remotes: inout RemotesState
    ) -> (gone: [RemoteMachine], back: [RemoteMachine]) {
        let changes = remotesReduce(remotes: &remotes, action: .loaded(RemoteMachineList(machines: machines)))

        #expect(changes.effects.isEmpty)

        return (changes.gone, changes.back)
    }

    // MARK: Changing the list

    /// The machines are those of the file once it is read again, and none before.
    @Test func changeIsWrittenAndTheListReadAgain() {
        var remotes = RemotesState(machines: [playground])
        let edit = RemotesEdit.change("Playground", MachineChange(isEnabled: false))

        #expect(remotesReduce(remotes: &remotes, action: .changed(edit)).effects == [.write(edit)])
        #expect(remotesReduce(remotes: &remotes, action: .written).effects == [.load])
        #expect(remotes == RemotesState(machines: [playground]))
    }

    @Test(arguments: ["", " a", "a\nb", "\u{200B}"])
    func nameThatWouldNotBeReadAsWrittenIsNotWritten(name: String) {
        var remotes = RemotesState(machines: [playground])

        for edit in [RemotesEdit.add(.sample(name: name)), .change("Playground", MachineChange(name: name))] {
            #expect(remotesReduce(remotes: &remotes, action: .changed(edit)).effects.isEmpty)
        }
    }

    @Test func changeThatWasNotMadeIsSaidUntilItIsRead() {
        var remotes = RemotesState(machines: [playground])

        #expect(remotesReduce(remotes: &remotes, action: .writeFailed(message: "read-only")).effects == [.load])
        #expect(remotes == RemotesState(machines: [playground], writeFailure: "read-only"))

        remotesReduce(remotes: &remotes, action: .writeFailureDismissed)

        #expect(remotes == RemotesState(machines: [playground]))
    }

    /// Another order is no reason to connect to a machine anew.
    @Test func machinesInAnotherOrderAreNeitherGoneNorBack() {
        var remotes = RemotesState(machines: [playground, attic, buildBox])
        let changes = read([buildBox, attic, playground], into: &remotes)

        #expect(changes.gone.isEmpty)
        #expect(changes.back.isEmpty)
        #expect(remotes.machines == [buildBox, attic, playground])
    }

    // MARK: The state

    @Test func machinesThatWereReadReplaceTheOnesKnownBefore() {
        var remotes = RemotesState(machines: [playground])

        _ = read([buildBox, playground], into: &remotes)

        #expect(remotes == RemotesState(machines: [buildBox, playground]))
    }

    @Test func listThatWasReadWithNothingInItTakesTheMachinesAway() {
        var remotes = RemotesState(machines: [playground])

        _ = read([], into: &remotes)

        #expect(remotes == RemotesState())
    }

    @Test func whatWasLeftOutOfTheListIsKeptAndReplacedByTheNextRead() {
        var remotes = RemotesState(machines: [playground], problems: [.duplicateName("Attic")])
        let list = RemoteMachineList(machines: [playground], problems: [.unknownField("enable", position: 1)])

        remotesReduce(remotes: &remotes, action: .loaded(list))

        #expect(remotes == RemotesState(machines: [playground], problems: [.unknownField("enable", position: 1)]))
    }

    @Test func listThatCouldNotBeReadKeepsTheMachinesAndWhatWasLeftOutAndSaysWhy() {
        var remotes = RemotesState(machines: [playground], problems: [.duplicateName("Attic")])

        let changes = remotesReduce(remotes: &remotes, action: .loadFailed(message: "not JSON"))

        #expect(remotes == RemotesState(machines: [playground], problems: [.duplicateName("Attic")], failure: "not JSON"))
        #expect(changes.gone.isEmpty)
        #expect(changes.back.isEmpty)
    }

    @Test func listThatIsReadAfterAFailureIsNoFailureAnyMore() {
        var remotes = RemotesState(machines: [playground], failure: "not JSON")

        _ = read([buildBox], into: &remotes)

        #expect(remotes == RemotesState(machines: [buildBox]))
    }

    @Test func machineThatIsSwitchedOffIsKnownAndNotOffered() {
        let remotes = RemotesState(machines: [buildBox, playground])

        #expect(remotes.offered == [playground])
        #expect(remotes.machine(named: "Build box") == buildBox)
        #expect(remotes.machine(named: "Cellar") == nil)
    }

    // MARK: Machines that came and went

    @Test func firstReadBringsEveryMachineThatIsInUse() {
        var remotes = RemotesState()

        let changes = read([playground, buildBox, attic], into: &remotes)

        #expect(changes.gone.isEmpty)
        #expect(changes.back == [playground, attic])
    }

    @Test func readThatChangesNothingBringsAndTakesNothing() {
        var remotes = RemotesState(machines: [playground, buildBox])

        let changes = read([buildBox, playground], into: &remotes)

        #expect(changes.gone.isEmpty)
        #expect(changes.back.isEmpty)
    }

    @Test func machineThatIsAddedIsBack() {
        var remotes = RemotesState(machines: [playground])

        let changes = read([playground, attic], into: &remotes)

        #expect(changes.gone.isEmpty)
        #expect(changes.back == [attic])
    }

    @Test func machineThatIsRemovedIsGone() {
        var remotes = RemotesState(machines: [playground, attic])

        let changes = read([attic], into: &remotes)

        #expect(changes.gone == [playground])
        #expect(changes.back.isEmpty)
    }

    @Test func machineThatIsSwitchedOffIsGoneAsItWas() {
        var remotes = RemotesState(machines: [playground])

        let changes = read([.sample(name: "Playground", isEnabled: false)], into: &remotes)

        #expect(changes.gone == [playground])
        #expect(changes.back.isEmpty)
    }

    @Test func machineThatIsSwitchedOnIsBack() {
        var remotes = RemotesState(machines: [buildBox])
        let switchedOn = RemoteMachine.sample(name: "Build box", destination: "ci@build.example.com")

        let changes = read([switchedOn], into: &remotes)

        #expect(changes.gone.isEmpty)
        #expect(changes.back == [switchedOn])
    }

    @Test func machineThatIsSwitchedOffAndRemovedWasNotThereToGo() {
        var remotes = RemotesState(machines: [buildBox])

        let changes = read([], into: &remotes)

        #expect(changes.gone.isEmpty)
        #expect(changes.back.isEmpty)
    }

    @Test func machineWithAnotherDestinationIsGoneAsItWasAndBackAsItIs() {
        var remotes = RemotesState(machines: [playground, attic])
        let moved = RemoteMachine.sample(name: "Playground", destination: "claude@192.0.2.7")

        let changes = read([moved, attic], into: &remotes)

        #expect(changes.gone == [playground])
        #expect(changes.back == [moved])
    }

    @Test func machineThatIsRenamedIsGoneUnderItsOldNameAndBackUnderItsNew() {
        var remotes = RemotesState(machines: [playground])
        let renamed = RemoteMachine.sample(name: "Sandbox")

        let changes = read([renamed], into: &remotes)

        #expect(changes.gone == [playground])
        #expect(changes.back == [renamed])
    }
}
