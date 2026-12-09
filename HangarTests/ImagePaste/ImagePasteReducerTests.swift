//
//  ImagePasteReducerTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// Images pasted into a tab on another machine: where they go, what is pasted once
/// they are kept, and what the window says about them.
struct ImagePasteReducerTests {
    private static let playground = RemoteMachine.sample(name: "Playground")
    private static let work = RemoteMachine.sampleMac(name: "Work")
    private static let tab = tabID(2, 1)
    private static let image = PastedImage.data(Data([1, 2, 3]))

    // The part's own reducer, with the target as given.

    @Test func aPasteIntoATabOnAReachedMachineSendsTheImagesThereAndSaysSo() {
        var state = ImagePasteState()

        let effects = imagePasteReduce(state: &state, action: .pasted(Self.tab, [Self.image]), target: .machine(Self.playground))

        #expect(effects == [.stage(Self.tab, [Self.image], on: Self.playground)])
        #expect(state.notes == [Self.tab: .sending(machine: "Playground")])
    }

    @Test func aSecondPasteWhileTheFirstIsOnItsWayIsNotTaken() {
        var state = ImagePasteState(notes: [Self.tab: .sending(machine: "Playground")])
        let before = state

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, [Self.image]), target: .machine(Self.playground)).isEmpty)
        #expect(state == before)
    }

    @Test func aPasteIntoATabWhoseMachineIsNotReachedSendsNothingAndSaysSoForAWhile() {
        var state = ImagePasteState(shown: 4)

        let effects = imagePasteReduce(state: &state, action: .pasted(Self.tab, [Self.image]), target: .notReached("Work"))

        #expect(effects == [.endNote(Self.tab, number: 5)])
        #expect(state == ImagePasteState(notes: [Self.tab: .notReached(machine: "Work")], numbers: [Self.tab: 5], shown: 5))
    }

    @Test func aPasteIntoATabOnThisMacDoesNothing() {
        var state = ImagePasteState()

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, [Self.image]), target: .none).isEmpty)
        #expect(state == ImagePasteState())
    }

    @Test func keptImagesArePastedAsTheirPathsThereSeparatedBySpaces() {
        var state = ImagePasteState(notes: [Self.tab: .sending(machine: "Playground")])
        let paths = ["/tmp/hangar-images-1000/image-20261209-101500-4242.png", "/tmp/my images/image-2.jpg"]

        let effects = imagePasteReduce(state: &state, action: .staged(Self.tab, paths: paths), target: .machine(Self.playground))

        // The machine's own names are bare; a temporary folder with a space is escaped.
        #expect(effects == [.paste(Self.tab, #"/tmp/hangar-images-1000/image-20261209-101500-4242.png /tmp/my\ images/image-2.jpg"#)])
        #expect(state == ImagePasteState())
    }

    @Test func anImageThatWasNotKeptPastesNothingAndSaysWhy() {
        var state = ImagePasteState(notes: [Self.tab: .sending(machine: "Work")])

        let effects = imagePasteReduce(state: &state, action: .failed(Self.tab, .tooLarge), target: .machine(Self.work))

        #expect(effects == [.endNote(Self.tab, number: 1)])
        #expect(state == ImagePasteState(notes: [Self.tab: .failed(.tooLarge, machine: "Work")], numbers: [Self.tab: 1], shown: 1))
        #expect(state.notes[Self.tab]?.text == "The image was not sent: it is larger than 16 MB.")
    }

    @Test func aNoteEndsWithItsNumberAndNotWithAnOlderOnes() {
        var state = ImagePasteState(notes: [Self.tab: .notReached(machine: "Work")], numbers: [Self.tab: 2], shown: 2)
        let before = state

        #expect(imagePasteReduce(state: &state, action: .noteEnded(Self.tab, number: 1), target: .none).isEmpty)
        #expect(state == before)

        #expect(imagePasteReduce(state: &state, action: .noteEnded(Self.tab, number: 2), target: .none).isEmpty)
        #expect(state == ImagePasteState(shown: 2))
    }

    @Test func aNoteThatGoesAwayByItselfDoesNotEndTheSendingAfterIt() {
        var state = ImagePasteState(notes: [Self.tab: .notReached(machine: "Playground")], numbers: [Self.tab: 1], shown: 1)

        _ = imagePasteReduce(state: &state, action: .pasted(Self.tab, [Self.image]), target: .machine(Self.playground))
        _ = imagePasteReduce(state: &state, action: .noteEnded(Self.tab, number: 1), target: .none)

        #expect(state.notes[Self.tab] == .sending(machine: "Playground"))
    }

    // Where the window sends them.

    private static func state(machine: RemoteMachine, phase: TabRelayPhase = .attached) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)
        var workspace = Workspace.sample(id: 2, tabs: [1], selected: 1, machine: machine.name)

        workspace.tabs[0].relay = TabRelay(phase: phase)
        state.workspaces.append(workspace)
        state.remotes.machines = [machine]

        return state
    }

    @Test func aTabOnALinuxMachineThatShowsItsSessionSendsThere() {
        #expect(Self.state(machine: Self.playground).imagePasteTarget(of: Self.tab) == .machine(Self.playground))
    }

    @Test func aTabThatWaitsForItsSessionDoesNot() {
        #expect(Self.state(machine: Self.playground, phase: .detached).imagePasteTarget(of: Self.tab) == .notReached("Playground"))
        #expect(Self.state(machine: Self.playground, phase: .reconnecting(hasView: true)).imagePasteTarget(of: Self.tab) == .notReached("Playground"))
    }

    @Test func aTabOnAMacSendsWhileTheMacIsReachedAlsoWithoutItsAgent() {
        var state = Self.state(machine: Self.work)

        #expect(state.imagePasteTarget(of: Self.tab) == .notReached("Work"))

        state.catalog.machines[.mac("Work")] = MachineCatalog(phase: .ready)

        #expect(state.imagePasteTarget(of: Self.tab) == .machine(Self.work))

        state.catalog.machines[.mac("Work")] = MachineCatalog(phase: .unreachable(.agentNotRunning))

        #expect(state.imagePasteTarget(of: Self.tab) == .machine(Self.work))

        state.catalog.machines[.mac("Work")] = MachineCatalog(phase: .unreachable(.notReached("no route to host")))

        #expect(state.imagePasteTarget(of: Self.tab) == .notReached("Work"))
    }

    @Test func aTabWhoseMachineLeftTheListIsNotReachedAndOneOnThisMacSendsNowhere() {
        var state = Self.state(machine: Self.playground)

        state.remotes.machines = []

        #expect(state.imagePasteTarget(of: Self.tab) == .notReached("Playground"))
        #expect(state.imagePasteTarget(of: tabID(1, 1)) == .none)
        #expect(state.imagePasteTarget(of: tabID(9, 9)) == .none)
    }

    @Test func theWindowSendsAPasteWhereTheTabIsAndShowsTheNoteOfTheSelectedTab() {
        var state = Self.state(machine: Self.playground)

        state.selection = 2

        expect(.imagePaste(.pasted(Self.tab, [Self.image])), on: &state, effects: [.imagePaste(.stage(Self.tab, [Self.image], on: Self.playground))]) {
            $0.imagePaste.notes[Self.tab] = .sending(machine: "Playground")
        }

        #expect(state.selectedImagePasteNote == .sending(machine: "Playground"))
    }
}
