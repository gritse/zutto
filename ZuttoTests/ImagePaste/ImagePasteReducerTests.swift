//
//  ImagePasteReducerTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient

/// Images pasted into a tab on another machine: where they go, when ⌃V is taken, what
/// is pasted once they are kept, and what the window says about them.
struct ImagePasteReducerTests {
    private static let playground = RemoteMachine.sample(name: "Playground")
    private static let work = RemoteMachine.sampleMac(name: "Work")
    private static let tab = tabID(2, 1)
    private static let shot = ImagePasteTrigger.files(["/Users/me/shot.png"])

    private static func context(_ target: ImagePasteTarget, claude: Bool = true, shown: Bool = true) -> ImagePasteContext {
        ImagePasteContext(target: target, runsClaudeCode: claude, isShown: shown)
    }

    private static let onPlayground = context(.machine(playground))

    // The part's own reducer, with the context as given.

    @Test func aPasteIntoATabOnAReachedMachineSendsTheImagesThereAndSaysSo() {
        var state = ImagePasteState()

        let effects = imagePasteReduce(state: &state, action: .pasted(Self.tab, .picture, from: .commandV), context: Self.onPlayground)

        #expect(effects == [.stage(Self.tab, .picture, on: Self.playground)])
        #expect(state.notes == [Self.tab: .sending(machine: "Playground", count: 1)])
    }

    @Test func commandVSendsAlsoWhereClaudeCodeDoesNotRun() {
        var state = ImagePasteState()

        let effects = imagePasteReduce(state: &state, action: .pasted(Self.tab, Self.shot, from: .commandV), context: Self.context(.machine(Self.playground), claude: false))

        #expect(effects == [.stage(Self.tab, Self.shot, on: Self.playground)])
    }

    @Test func controlVIsTakenOnlyWhereClaudeCodeRuns() {
        var state = ImagePasteState()

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, .picture, from: .controlV), context: Self.context(.machine(Self.playground), claude: false)) == [.passControlV(Self.tab)])
        #expect(state == ImagePasteState())

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, .picture, from: .controlV), context: Self.onPlayground) == [.stage(Self.tab, .picture, on: Self.playground)])
    }

    @Test func controlVWhereClaudeCodeDoesNotRunGoesOnEvenWhileSending() {
        var state = ImagePasteState(notes: [Self.tab: .sending(machine: "Playground", count: 1)])
        let before = state

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, .picture, from: .controlV), context: Self.context(.machine(Self.playground), claude: false)) == [.passControlV(Self.tab)])
        #expect(state == before)
    }

    @Test func aSecondPasteWhileTheFirstIsOnItsWayBeeps() {
        var state = ImagePasteState(notes: [Self.tab: .sending(machine: "Playground", count: 1)])
        let before = state

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, Self.shot, from: .commandV), context: Self.onPlayground) == [.beep])
        #expect(state == before)
    }

    /// A drop is ⌘V: also where Claude Code does not run, with the same beep while the
    /// tab sends and the same note where the machine is not reached.
    @Test func aDropIsTakenAsCommandVIs() {
        var state = ImagePasteState()

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, Self.shot, from: .drop), context: Self.context(.machine(Self.playground), claude: false)) == [.stage(Self.tab, Self.shot, on: Self.playground)])
        #expect(state.notes == [Self.tab: .sending(machine: "Playground", count: 1)])

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, Self.shot, from: .drop), context: Self.onPlayground) == [.beep])
        #expect(state.notes == [Self.tab: .sending(machine: "Playground", count: 1)])

        state = ImagePasteState()

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, Self.shot, from: .drop), context: Self.context(.notReached("Work"))) == [.endNote(Self.tab, number: 1)])
        #expect(state.notes == [Self.tab: .notReached(machine: "Work")])
    }

    @Test func moreImagesThanAPasteTakesSendNothingAndSaySo() {
        var state = ImagePasteState()
        let many = ImagePasteTrigger.files((1 ... 11).map { "/Users/me/\($0).png" })

        let effects = imagePasteReduce(state: &state, action: .pasted(Self.tab, many, from: .commandV), context: Self.onPlayground)

        #expect(effects == [.endNote(Self.tab, number: 1)])
        #expect(state.notes[Self.tab] == .failed(.tooMany, machine: "Playground", count: 11))
    }

    @Test func aPasteIntoATabWhoseMachineIsNotReachedSendsNothingAndSaysSoForAWhile() {
        var state = ImagePasteState(shown: 4)

        let effects = imagePasteReduce(state: &state, action: .pasted(Self.tab, .picture, from: .commandV), context: Self.context(.notReached("Work")))

        #expect(effects == [.endNote(Self.tab, number: 5)])
        #expect(state == ImagePasteState(notes: [Self.tab: .notReached(machine: "Work")], numbers: [Self.tab: 5], shown: 5))
    }

    @Test func aPasteIntoATabOnThisMacDoesNothingAndControlVGoesOn() {
        var state = ImagePasteState()

        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, .picture, from: .commandV), context: Self.context(.none)).isEmpty)
        #expect(imagePasteReduce(state: &state, action: .pasted(Self.tab, .picture, from: .controlV), context: Self.context(.none)) == [.passControlV(Self.tab)])
        #expect(state == ImagePasteState())
    }

    @Test func keptImagesArePastedAsTheirPathsThereSeparatedBySpaces() {
        var state = ImagePasteState(notes: [Self.tab: .sending(machine: "Playground", count: 2)])
        let paths = ["/run/user/1000/zutto-images/image-20261209-101500-0a1b2c3d.png", "/home/me/my cache/image-2.jpg"]

        let effects = imagePasteReduce(state: &state, action: .staged(Self.tab, paths: paths), context: Self.onPlayground)

        // The machine's own names are bare; a folder with a space is escaped.
        #expect(effects == [.paste(Self.tab, #"/run/user/1000/zutto-images/image-20261209-101500-0a1b2c3d.png /home/me/my\ cache/image-2.jpg"#, machine: "Playground")])
        #expect(state == ImagePasteState())
    }

    @Test func imagesThatWereNotKeptPasteNothingAndSayWhy() {
        var state = ImagePasteState(notes: [Self.tab: .sending(machine: "Work", count: 1)])

        let effects = imagePasteReduce(state: &state, action: .failed(Self.tab, .tooLarge), context: Self.context(.machine(Self.work)))

        #expect(effects == [.endNote(Self.tab, number: 1)])
        #expect(state == ImagePasteState(notes: [Self.tab: .failed(.tooLarge, machine: "Work", count: 1)], numbers: [Self.tab: 1], shown: 1))
        #expect(state.notes[Self.tab]?.text == "Nothing was sent: an image is larger than 16 MiB.")
    }

    @Test func aNoteOfATabThatIsNotShownWaitsForIt() {
        var state = ImagePasteState(notes: [Self.tab: .sending(machine: "Work", count: 2)])

        #expect(imagePasteReduce(state: &state, action: .failed(Self.tab, .failed(reason: "disk full")), context: Self.context(.machine(Self.work), shown: false)).isEmpty)
        #expect(state.numbers[Self.tab] == nil)
        #expect(state.notes[Self.tab]?.text == "Work did not keep the images: disk full")

        #expect(state.noteShown(in: tabID(9, 9)).isEmpty)
        #expect(state.noteShown(in: Self.tab) == [.endNote(Self.tab, number: 1)])
        #expect(state.noteShown(in: Self.tab).isEmpty)
    }

    @Test func pathsTheTabCouldNotTakeAreSaid() {
        var state = ImagePasteState()

        #expect(imagePasteReduce(state: &state, action: .notPasted(Self.tab, machine: "Work"), context: Self.context(.machine(Self.work))) == [.endNote(Self.tab, number: 1)])
        #expect(state.notes[Self.tab] == .notPasted(machine: "Work"))
    }

    @Test func aNoteEndsWithItsNumberAndNotWithAnOlderOnes() {
        var state = ImagePasteState(notes: [Self.tab: .notReached(machine: "Work")], numbers: [Self.tab: 2], shown: 2)
        let before = state

        #expect(imagePasteReduce(state: &state, action: .noteEnded(Self.tab, number: 1), context: Self.context(.none)).isEmpty)
        #expect(state == before)

        #expect(imagePasteReduce(state: &state, action: .noteEnded(Self.tab, number: 2), context: Self.context(.none)).isEmpty)
        #expect(state == ImagePasteState(shown: 2))
    }

    @Test func aNoteThatGoesAwayByItselfDoesNotEndTheSendingAfterIt() {
        var state = ImagePasteState(notes: [Self.tab: .notReached(machine: "Playground")], numbers: [Self.tab: 1], shown: 1)

        _ = imagePasteReduce(state: &state, action: .pasted(Self.tab, .picture, from: .commandV), context: Self.onPlayground)
        _ = imagePasteReduce(state: &state, action: .noteEnded(Self.tab, number: 1), context: Self.context(.none))

        #expect(state.notes[Self.tab] == .sending(machine: "Playground", count: 1))
    }

    @Test func notesOfTabsThatAreGoneAreForgotten() {
        var state = ImagePasteState(notes: [Self.tab: .sending(machine: "Work", count: 1), tabID(3, 1): .notReached(machine: "Work")], numbers: [tabID(3, 1): 1], shown: 1)

        state.forgetTabs(notIn: [Self.tab])

        #expect(state == ImagePasteState(notes: [Self.tab: .sending(machine: "Work", count: 1)], shown: 1))
    }

    @Test func severalImagesAreSaidAsSeveral() {
        #expect(ImagePasteNote.sending(machine: "Work", count: 3).text == "Sending 3 images to Work…")
        #expect(ImagePasteNote.sending(machine: "Work", count: 1).text == "Sending the image to Work…")
    }

    // What the window knows of the tab.

    /// A window with a tab of the machine's catalog, whose machine is reached unless
    /// said otherwise.
    private static func state(machine: RemoteMachine, phase: TabRelayPhase = .attached, claude: Bool = false, reached: Bool = true) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)
        var workspace = Workspace.sample(id: 2, tabs: [1], selected: 1, claudeCode: claude ? [1] : [], machine: machine.name)

        workspace.tabs[0].relay = TabRelay(phase: phase)
        state.workspaces.append(workspace)
        state.remotes.machines = [machine]

        if reached {
            state.catalog.machines[.machine(machine.name)] = MachineCatalog(phase: .ready)
        }

        return state
    }

    @Test func aTabOnALinuxMachineThatShowsItsSessionSendsThere() {
        #expect(Self.state(machine: Self.playground).imagePasteTarget(of: Self.tab) == .machine(Self.playground))
    }

    @Test func aTabThatWaitsForItsSessionDoesNot() {
        #expect(Self.state(machine: Self.playground, phase: .detached).imagePasteTarget(of: Self.tab) == .notReached("Playground"))
        #expect(Self.state(machine: Self.playground, phase: .reconnecting(hasView: true)).imagePasteTarget(of: Self.tab) == .notReached("Playground"))
    }

    @Test(arguments: [work, playground])
    func aTabSendsWhileItsMachineIsReachedAlsoWithoutItsAgent(machine: RemoteMachine) {
        var state = Self.state(machine: machine, reached: false)
        let name = machine.name

        #expect(state.imagePasteTarget(of: Self.tab) == .notReached(name))

        state.catalog.machines[.machine(name)] = MachineCatalog(phase: .ready)

        #expect(state.imagePasteTarget(of: Self.tab) == .machine(machine))

        state.catalog.machines[.machine(name)] = MachineCatalog(phase: .unreachable(.agentNotRunning))

        #expect(state.imagePasteTarget(of: Self.tab) == .machine(machine))

        // After Reconnect.
        state.catalog.machines[.machine(name)] = MachineCatalog(phase: .connecting)

        #expect(state.imagePasteTarget(of: Self.tab) == .machine(machine))

        state.catalog.machines[.machine(name)] = MachineCatalog(phase: .unreachable(.notReached("no route to host")))

        #expect(state.imagePasteTarget(of: Self.tab) == .notReached(name))
    }

    @Test func aTabWhoseMachineLeftTheListIsNotReachedAndOneOnThisMacSendsNowhere() {
        var state = Self.state(machine: Self.playground)

        state.remotes.machines = []

        #expect(state.imagePasteTarget(of: Self.tab) == .notReached("Playground"))
        #expect(state.imagePasteTarget(of: tabID(1, 1)) == .none)
        #expect(state.imagePasteTarget(of: tabID(9, 9)) == .none)
    }

    @Test func theContextSaysWhetherClaudeCodeRunsAndTheTabIsShown() {
        var state = Self.state(machine: Self.playground, claude: true)

        #expect(state.imagePasteContext(of: Self.tab) == ImagePasteContext(target: .machine(Self.playground), runsClaudeCode: true, isShown: false))

        state.selection = 2

        #expect(state.imagePasteContext(of: Self.tab).isShown)
        #expect(!Self.state(machine: Self.playground).imagePasteContext(of: Self.tab).runsClaudeCode)
    }

    @Test func theWindowSendsAPasteWhereTheTabIsAndShowsTheNoteOfTheSelectedTab() {
        var state = Self.state(machine: Self.playground)

        state.selection = 2

        expect(.imagePaste(.pasted(Self.tab, .picture, from: .commandV)), on: &state, effects: [.imagePaste(.stage(Self.tab, .picture, on: Self.playground))]) {
            $0.imagePaste.notes[Self.tab] = .sending(machine: "Playground", count: 1)
        }

        #expect(state.shownPanes?.panes.first?.imagePasteNote == .sending(machine: "Playground", count: 1))
    }

    @Test func aNoteThatWaitedStartsGoingAwayWhenItsTabIsSelected() {
        var state = Self.state(machine: Self.playground)

        state.imagePaste.notes[Self.tab] = .notReached(machine: "Playground")

        expect(.selectWorkspace(2), on: &state, effects: [.imagePaste(.endNote(Self.tab, number: 1))]) {
            $0.selection = 2
            $0.imagePaste.numbers[Self.tab] = 1
            $0.imagePaste.shown = 1
        }
    }
}
