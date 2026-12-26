//
//  SharedLibraryTests.swift
//  ZuttoTerminalTests
//

#if os(iOS)

import Foundation
import SwiftTerm
import Testing
import UIKit
import ZuttoClient
import ZuttoProtocol

/// What an app for iOS is handed by the shared library for its way to a machine, for
/// leaving and coming back, for its terminal view, for an open tab and for a change
/// it asks of a machine's agent, used as the engine's own files use it: this file
/// imports the library plainly, so every declaration it names is one that is reached
/// from outside its package. What each of them does is tested where the library's
/// tests are, in the Mac app's.
@MainActor
struct SharedLibraryTests {
    /// A machine as the app names it to the library: by an id of its own.
    private static let machine = CatalogMachine.machine("5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E")

    /// A way to a machine that answers what a test says, and keeps the lines it was
    /// handed to run.
    @MainActor
    private final class Way: MachineConnection {
        var answer: SessionLaunchError?
        var lines: [String] = []

        func whenOpen() async -> SessionLaunchError? {
            answer
        }

        func run(_ command: AgentCommand) async throws(SessionLaunchError) -> any MachineProgram {
            lines.append(command.line)

            throw .sessionsRefused
        }

        func doubt() {}
    }

    /// A terminal view of the app's, with nothing behind it.
    private final class View: TerminalView, SessionTerminal {
        var onInput: (ArraySlice<UInt8>) -> Void = { _ in }
        var onResize: () -> Void = {}
        var onRestyle: () -> Void = {}
        var refusesTyping = false

        var windowColors: WindowColors? {
            nil
        }
    }

    private func channel(over way: Way, kind: RemoteMachineKind) -> RemoteAgentChannel {
        RemoteAgentChannel(name: "5B1D2C3E", kind: kind, connection: way, build: .debug)
    }

    /// An SSH library is handed one line to run: the app reads it off the command.
    @Test func theAgentsCommandIsReadAsOneLine() async {
        let way = Way()

        _ = try? await channel(over: way, kind: .mac).connect()

        #expect(way.lines == [#""$HOME/Library/Application Support/Zutto.debug/bin/zutto-session" connect"#])
    }

    /// The app's way says that it waits for the person, the channel hands that on,
    /// and the reducer tries nothing until the person does.
    @Test func aWayThatWaitsForThePersonIsTriedByThePersonAlone() async {
        let way = Way()
        var thrown: CatalogTrouble?

        way.answer = .needsThePerson(reason: "unknownHostKey")

        do {
            _ = try await channel(over: way, kind: .linux).connect()
        } catch {
            thrown = error
        }

        #expect(thrown == .needsThePerson("unknownHostKey"))
        #expect(way.lines == [])

        var catalog = CatalogState(zutto: "a phone")

        #expect(beginCatalog(of: Self.machine, in: &catalog) == [.connect(Self.machine)])
        #expect(catalogReduce(catalog: &catalog, action: .unreachable(Self.machine, .needsThePerson("unknownHostKey"))).effects == [])
        #expect(catalog.machines[Self.machine]?.phase == .unreachable(.needsThePerson("unknownHostKey")))
        #expect(catalogReduce(catalog: &catalog, action: .retryDue(Self.machine)).effects == [])
        #expect(catalogReduce(catalog: &catalog, action: .retry(Self.machine)).effects == [.connect(Self.machine)])
    }

    /// Leaving ends the connection to a machine's agent, and only the return makes
    /// it again, once.
    @Test func aMachineIsLeftAndReturnedTo() {
        var catalog = CatalogState(zutto: "a phone")

        _ = beginCatalog(of: Self.machine, in: &catalog)

        #expect(catalogReduce(catalog: &catalog, action: .returned(Self.machine)).effects == [])
        #expect(catalogReduce(catalog: &catalog, action: .left(Self.machine)).effects == [.disconnect(Self.machine)])
        #expect(catalogReduce(catalog: &catalog, action: .retry(Self.machine)).effects == [])
        #expect(catalogReduce(catalog: &catalog, action: .returned(Self.machine)).effects == [.connect(Self.machine)])
        #expect(catalogReduce(catalog: &catalog, action: .returned(Self.machine)).effects == [])
    }

    /// A view that was laid out says its size, for the app to tell the session
    /// before the view is attached.
    @Test func aViewThatWasLaidOutSaysItsSize() {
        let view = View(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        let session = FakeRelaySession()

        view.layoutIfNeeded()

        let size = view.terminalSize

        #expect(size.cols == view.terminalDimensions.cols)
        #expect(size.rows == view.terminalDimensions.rows)
        #expect(size.cols > 1)
        #expect(size.rows > 1)

        session.resize(to: size)
    }

    /// The rules of an open tab, told everything they can be told, as the app will
    /// tell them: each function is called here, so that one the app cannot reach
    /// fails to compile.
    @Test func anOpenTabFollowsTheSharedRules() {
        let tries = SessionAttachmentTries(notListening: 20, withoutAnswer: 2)
        let attaching: [SessionAttachmentEffect] = [.attach(takingBack: false)]
        var tab = SessionAttachment(phase: .unattached)

        // Shown and painted; its connection lost, and its wait over while its
        // machine is not reached, and once it is.
        #expect(tab.show(sessionRuns: true) == attaching)

        tab.attached()

        #expect(tab.phase == .attached)
        #expect(tab.lost(.connectionLost, onAnotherMachine: true, tries: tries) == [.refuseTyping, .attachLater])
        #expect(tab.phase.isReconnecting)
        #expect(tab.attachDue(machineIsReached: false, sessionRuns: true) == [])
        #expect(tab.attachDue(machineIsReached: true, sessionRuns: true) == [.letGo] + attaching)

        // Its machine gone, and back.
        tab.attached()

        #expect(tab.machineWentAway() == [.refuseTyping])
        #expect(tab.machineIsBack(sessionRuns: true) == [.letGo] + attaching)

        // Shown by another Zutto while it waits, taken back, taken again, and freed.
        tab.attached()

        #expect(tab.machineWentAway() == [.refuseTyping])
        #expect(tab.shownElsewhere() == [.letGo])
        #expect(tab.phase.loss == .replaced)
        #expect(tab.takeBack(attachesNow: true) == [.letGo, .attach(takingBack: true)])
        #expect(tab.lost(.replaced, onAnotherMachine: true, tries: tries) == [])
        #expect(tab.unshown() == [.letGo])

        // Its session ended; a start refused, tried again, and a start that came.
        #expect(tab.show(sessionRuns: true) == attaching)

        tab.attached()

        #expect(tab.lost(.sessionEnded, onAnotherMachine: true, tries: tries) == [])
        #expect(tab.startAsked() == [.letGo])

        tab.startRefused()

        #expect(tab.phase.loss == .unreachable)
        #expect(tab.tryAgain() == [.letGo])
        #expect(tab.startAsked() == [])
        #expect(tab.started() == attaching)

        // Its session ended and started again by another; and the tab put away.
        tab.attached()

        #expect(tab.lost(.sessionEnded, onAnotherMachine: true, tries: tries) == [])
        #expect(tab.restarted() == [.letGo])
        #expect(tab.show(sessionRuns: true) == attaching)

        tab.attached()

        #expect(tab.putAway() == [.letGo])
        #expect(tab.phase == .unattached)
        #expect(tab.tries == 0)
    }

    /// A change is asked of a machine's agent by its catalog's ids alone, as the app
    /// will ask it: each function is called here, so that one the app cannot reach
    /// fails to compile. Work has the tabs 1, 2 and 3, of which 3 ended; Lab and the
    /// folder are empty.
    @Test func aChangeIsAskedByTheCatalogsIdsAlone() throws {
        let work = "0C1D2E3F-4A5B-4C6D-8E9F-000000000001"
        let lab = "0C1D2E3F-4A5B-4C6D-8E9F-000000000002"
        let folder = "7E0F1A2B-3C4D-4E5F-8A6B-000000000001"
        let tabs = (1...3).map { "8F3A1C02-77E4-4B19-9A2B-00000000000\($0)" }

        let told = Catalog(
            id: "6B1F2C3D-4E5F-4A6B-8C7D-9E0F1A2B3C4D",
            revision: 1,
            workspaces: [CatalogWorkspace(id: work, number: 1, name: "Work"), CatalogWorkspace(id: lab, number: 2)],
            sessions: [
                CatalogSession(id: tabs[0], socket: "", workspace: work, name: "build"),
                CatalogSession(id: tabs[1], socket: "", workspace: work),
                CatalogSession(id: tabs[2], socket: "", workspace: work, state: .ended, endReason: .exited),
            ],
            folders: [CatalogFolder(id: folder, name: "Infra")]
        )

        var catalog = CatalogState(zutto: "a phone")

        _ = beginCatalog(of: Self.machine, in: &catalog)
        catalogReduce(catalog: &catalog, action: .connected(Self.machine, seed: UUID(), build: .debug))
        catalogReduce(catalog: &catalog, action: .told(Self.machine, .snapshot(told)))
        catalogReduce(catalog: &catalog, action: .replied(Self.machine, .done(id: 1, revision: 1)))

        var known = try #require(catalog.machines[Self.machine])

        #expect(known.phase == .ready)

        // A workspace with its first tab, and a tab, under ids the app makes.
        let made = [known.makeID(), known.makeID(), known.makeID()].compactMap { $0 }

        try #require(made.count == 3)

        let (workspace, first, third) = (made[0], made[1], made[2])

        #expect(known.askForWorkspace(workspace, number: 3, inFolder: folder, withTab: first).map(\.id) == [2, 3])
        #expect(known.askForTab(third, in: work, directory: "/tmp").id == 4)

        // A name as it was typed, and the automatic one again for a name of blanks,
        // which the app makes `nil` first.
        #expect(known.askForChanges(MachineCatalog.renaming(session: tabs[0], in: work, to: " notes ")).map(\.name) == ["notes"])
        #expect(known.askForChanges(MachineCatalog.renaming(workspace: work, to: CatalogEditing.name("  "))).map(\.id) == [6])
        #expect(MachineCatalog.renaming(workspace: work, to: "  ").isEmpty)

        // A tab within its strip and to another workspace, and a workspace into a folder.
        #expect(known.askForChanges(known.moving(sessions: [tabs[1]], before: tabs[0], in: work)).map(\.index) == [0])
        #expect(known.askForChanges(known.moving(sessions: [tabs[0]], toEndOf: lab)).map(\.workspace) == [lab])
        #expect(known.askForChanges(known.moving(items: [lab], before: nil, inFolder: folder)).map(\.index) == [1])

        // An ended tab started again, a tab closed, and its workspace if it is empty then.
        #expect(known.askToRestart(tabs[2])?.id == 10)
        #expect(known.askToClose(sessions: [tabs[1]], in: work).map(\.id) == [11])
        #expect(known.askToClose(workspace: lab, onlyIfEmpty: true).onlyIfEmpty == true)

        // Everything asked waits for its answer, and is shown meanwhile.
        #expect(known.pending.keys.sorted() == Array(2...12))
        #expect(known.view?.sessions(in: work).map(\.id) == [tabs[2], third])
        #expect(known.view?.sessions(in: lab).map(\.id) == [tabs[0]])
        #expect(known.view?.workspace(lab)?.folder == folder)

        catalog.machines[Self.machine] = known

        #expect(catalog.machines[Self.machine]?.isStarting(tabs[2]) == true)
    }

    /// What an app that lists one machine's panes as rows asks beside that, called
    /// here for the same reason: the number of a new workspace, a pane moved to any
    /// place of any strip, whether what was given up was done after all, and what
    /// the catalog would refuse.
    @Test func anAppThatListsPanesAsksByTheCatalogsIdsToo() throws {
        let work = "0C1D2E3F-4A5B-4C6D-8E9F-000000000001"
        let lab = "0C1D2E3F-4A5B-4C6D-8E9F-000000000003"
        let tabs = (1...3).map { "8F3A1C02-77E4-4B19-9A2B-00000000000\($0)" }

        let told = Catalog(
            id: "6B1F2C3D-4E5F-4A6B-8C7D-9E0F1A2B3C4D",
            revision: 1,
            workspaces: [CatalogWorkspace(id: work, number: 1), CatalogWorkspace(id: lab, number: 3)],
            sessions: [
                CatalogSession(id: tabs[0], socket: "", workspace: work),
                CatalogSession(id: tabs[1], socket: "", workspace: work),
                CatalogSession(id: tabs[2], socket: "", workspace: lab),
            ]
        )

        var catalog = CatalogState(zutto: "a phone")

        _ = beginCatalog(of: Self.machine, in: &catalog)
        catalogReduce(catalog: &catalog, action: .connected(Self.machine, seed: UUID(), build: .debug))
        catalogReduce(catalog: &catalog, action: .told(Self.machine, .snapshot(told)))
        catalogReduce(catalog: &catalog, action: .replied(Self.machine, .done(id: 1, revision: 1)))

        var known = try #require(catalog.machines[Self.machine])

        #expect(known.freeWorkspaceNumber == 2)

        // A tab of another workspace before a tab of this one.
        let asked = known.askForChanges(known.moving(panes: [tabs[2]], before: tabs[1], into: work))

        #expect(asked.map(\.index) == [1])
        #expect(known.view?.sessions(in: work).map(\.id) == [tabs[0], tabs[2], tabs[1]])

        // The agent has not made it, and a tab that is gone is closed already; what it
        // told is its catalog as it is now.
        #expect(known.isCatalogKnown)
        #expect(!known.isDone(asked))
        #expect(known.isDone([.close(id: 9, workspace: work, session: "8F3A1C02-77E4-4B19-9A2B-000000000009")]))

        // What the catalog would refuse, in its words, where `askForChanges` asks nothing.
        let gone = MachineCatalog.renaming(session: "8F3A1C02-77E4-4B19-9A2B-000000000009", in: work, to: "late")

        #expect(known.wordsRefusing(gone)?.isEmpty == false)
        #expect(known.askForChanges(gone).isEmpty)

        // And what is said of a refusal whose words an app cleaned away.
        #expect(MachineCatalog.words(refusingWith: 70) == "status 70")
    }
}

#endif
