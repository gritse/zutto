//
//  RemoteMacCatalogTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A Mac in the list (`"kind": "mac"`) in the window: its catalog beside this Mac's,
/// with the same ids, kept apart, and its standing in its header.
struct RemoteMacCatalogTests {
    private typealias M = RemoteMacSamples

    // MARK: Two catalogs with the same ids

    @Test func twoCatalogsWithTheSameIDsAreTwoGroupsOfWorkspaces() throws {
        let state = M.both()
        let mine = try #require(M.thisMacsWorkspace(state))
        let theirs = try #require(M.macWorkspace(state))

        #expect(state.workspaces.count == 2)
        #expect(mine.catalog == theirs.catalog)
        #expect(mine.tabs.map(\.relay?.session) == theirs.tabs.map(\.relay?.session))
        #expect(state.catalogMachine(of: mine) == .thisMac)
        #expect(state.catalogMachine(of: theirs) == M.mac)
        #expect(M.section(state)?.workspaces.map(\.id) == [theirs.id])
    }

    /// The Mac renames its session: this Mac's tab of the same id stays as it was,
    /// and so does this Mac's catalog.
    @Test func anEventOfTheMacChangesOnlyItsOwnWorkspaces() throws {
        var state = M.both()
        var renamed = CatalogSamples.session

        renamed.name = "remote build"

        let thisMacsCatalog = state.catalog.machines[.thisMac]

        workspacesReduce(state: &state, action: .catalog(.told(M.mac, .session(CatalogEvent.sessionChangedWord, renamed, revision: 4))))

        #expect(M.macWorkspace(state)?.tabs.map(\.name) == ["remote build"])
        #expect(M.thisMacsWorkspace(state)?.tabs.map(\.name) == ["build"])
        #expect(state.catalog.machines[.thisMac] == thisMacsCatalog)
    }

    /// A session started on the Mac attaches the Mac's tab, through the Mac, and no
    /// tab of this Mac's with the same session.
    @Test func aSessionStartedOnTheMacAttachesItsTabThere() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))

        state.selection = workspace.id

        let asked = workspacesReduce(state: &state, action: .tabs(.newTab, in: workspace.id))
        let create = try #require(CatalogWindowSamples.sent(asked).first)
        let tab = try #require(M.macWorkspace(state)?.selectedTab)

        #expect(asked.contains(.catalog(.send(M.mac, create))))

        // The agent tells the session before it answers.
        var catalog = CatalogSamples.catalog(revision: 3)
        let applied = catalog.apply(create, socketFolder: "/tmp")

        for event in applied.events {
            workspacesReduce(state: &state, action: .catalog(.told(M.mac, event)))
        }

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(M.mac, applied.reply)))
        let socket = applied.events.compactMap(\.session?.socket).first

        #expect(effects.contains(.tabs(.attachSession(tab, socket: socket, on: M.work))))
        #expect(!effects.contains { if case .tabs(.rejoinSession) = $0 { true } else { false } })
    }

    // MARK: Labels

    /// An unnamed tab of a Mac in the list is called as one of this Mac's is: after
    /// the agent's title, or else the directory the agent says its shell is in, whole;
    /// never after the machine once that is known. Its workspace follows it. This Mac's tab keeps its label; a Linux machine's tab is
    /// still called after its machine.
    @Test func unnamedTabOfAMacIsCalledAfterItsTitleElseItsDirectory() throws {
        var state = M.both()
        var unnamed = CatalogSamples.session

        unnamed.name = nil

        workspacesReduce(state: &state, action: .catalog(.told(M.mac, .session(CatalogEvent.sessionChangedWord, unnamed, revision: 4))))

        let session = CatalogSamples.sessionID
        let facts = CatalogEvent.facts([session: CatalogFacts(directory: "/Users/work/src/app", executable: "/bin/zsh", pid: 7, atPrompt: true)])

        workspacesReduce(state: &state, action: .catalog(.told(M.mac, facts)))

        let tab = try #require(M.macWorkspace(state)?.tabStripEntries(isNumbered: false).first)

        #expect(tab.label == "/Users/work/src/app")
        #expect(tab.isFallbackLabel)
        #expect(M.macWorkspace(state)?.windowTitle(.tab, numbersTabs: false, workspaceTitle: .tab) == "/Users/work/src/app")
        #expect(M.macWorkspace(state)?.tabStripEntries(isNumbered: true).first?.label == "1")
        #expect(M.macWorkspace(state)?.automaticName(following: .tab) == "/Users/work/src/app")
        #expect(M.macWorkspace(state)?.automaticName(following: .directory) == "app")

        let index = try #require(state.workspaces.firstIndex { $0.machine == M.work.id })

        state.workspaces[index].tabs[0].relay?.phase = .unattached
        workspacesReduce(state: &state, action: .catalog(.told(M.mac, .status([:], titles: [session: "work job"]))))

        #expect(M.macWorkspace(state)?.tabStripEntries(isNumbered: false).first?.label == "work job")
        #expect(M.thisMacsWorkspace(state)?.tabStripEntries(isNumbered: false).first?.label == "build")

        var linux = Workspace.sample(tabs: [1], selected: 1)

        linux.machine = "Playground"
        linux.tabs[0].directory = "/home/me"

        #expect(linux.tabStripEntries(isNumbered: false).first?.label == "Playground")
        #expect(linux.tabStripEntries(isNumbered: false).first?.isFallbackLabel == false)
    }

    // MARK: Standing

    @Test func theHeaderSaysWhereTheWindowIsWithTheMacsAgent() {
        var state = M.both()

        #expect(M.section(state)?.status == .ready)
        #expect(M.section(state)?.takesNewWorkspaces == true)

        state.catalog.machines[M.mac]?.phase = .connecting

        #expect(M.section(state)?.status == .connecting)
        #expect(M.section(state)?.isConnecting == true)
        #expect(M.section(state)?.warning == nil)
        #expect(M.section(state)?.takesNewWorkspaces == false)

        for trouble in [CatalogTrouble.notReached("Connection refused"), .notInstalled, .agentNotRunning, .otherVersion, .handingOver] {
            state.catalog.machines[M.mac]?.phase = .unreachable(trouble)

            #expect(M.section(state)?.status == .agentUnreachable(trouble))
            #expect(M.section(state)?.warning?.contains(trouble.reason) == true)
            #expect(M.section(state)?.offersConnecting == true)
            #expect(M.section(state)?.takesNewWorkspaces == false)
        }
    }

    @Test func aMacWhoseAgentIsNotReachedSaysSoInPlaceOfATabThatIsNotConnected() throws {
        var state = M.both()

        state.selection = try #require(M.macWorkspace(state)).id
        state.catalog.machines[M.mac]?.phase = .unreachable(.agentNotRunning)

        #expect(state.selectedWorkspaceNote == .waiting(machine: "Work", .agentUnreachable(.agentNotRunning)))
    }

    @Test func reconnectOnTheHeaderTriesTheMacsAgentAgain() {
        var state = M.both()

        state.catalog.machines[M.mac]?.phase = .unreachable(.agentNotRunning)

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .reconnect))

        #expect(effects == [.catalog(.connect(M.mac))])
        #expect(state.catalog.machines[M.mac]?.phase == .connecting)
    }
}
