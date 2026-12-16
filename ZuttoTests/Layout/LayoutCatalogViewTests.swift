//
//  LayoutCatalogViewTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The layout with the catalog (0.6), still a file of version 2: how the window shows
/// this Mac's catalog, kept by the catalog's ids (`catalogs`, a key an older Zutto
/// skips), beside the workspaces of other machines and this Mac's of the old view,
/// unchanged; and a layout read without this Mac's tabs that ran in sessions, which
/// the catalog does not take over, with a copy of the file kept beside it.
@MainActor
final class LayoutCatalogViewTests {
    private let folder: TemporaryFolder
    private let file: URL

    init() throws {
        folder = try TemporaryFolder()
        file = folder.url.appending(path: "Zutto/layout.json")
    }

    private static let session = SavedSession(id: "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7081", folder: "zutto")

    /// A layout of version 2: an old-view workspace and a workspace of relay tabs on
    /// this Mac, one with both, and one on a Linux machine.
    private static let version2 = SavedLayout(
        version: SavedLayout.versionWithMachines,
        workspaces: [
            SavedWorkspace(id: 1, name: "Old view", tabs: [SavedTab(number: 1, directory: "/tmp")], createdTabCount: 1),
            SavedWorkspace(id: 2, name: "Relay", tabs: [SavedTab(number: 1, session: session)], createdTabCount: 1),
            SavedWorkspace(id: 3, tabs: [SavedTab(number: 1, session: session), SavedTab(number: 2)], selectedTab: 1, createdTabCount: 2),
            SavedWorkspace(id: 4, machine: "Playground", tabs: [SavedTab(number: 1, session: SavedSession(id: session.id, folder: "zutto", machine: "Playground"))], createdTabCount: 1),
        ],
        selection: 2,
        createdCount: 4
    )

    private func write(_ layout: SavedLayout) throws -> Data {
        let data = try JSONEncoder().encode(layout)

        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)

        return data
    }

    private var copy: URL {
        file.appendingPathExtension("v2")
    }

    // MARK: An older layout

    @Test func olderLayoutKeepsTheOldViewAndOtherMachinesAndDropsThisMacsSessions() {
        let upgraded = Self.version2.withoutThisMacsSessions()

        #expect(upgraded.droppedAny)
        #expect(upgraded.layout.workspaces.map(\.id) == [1, 3, 4])
        #expect(upgraded.layout.workspaces[0] == Self.version2.workspaces[0])
        #expect(upgraded.layout.workspaces[1].tabs == [SavedTab(number: 2)])
        #expect(upgraded.layout.workspaces[2] == Self.version2.workspaces[3])
        #expect(upgraded.layout.selection == 2)

        var plain = Self.version2

        plain.workspaces = [Self.version2.workspaces[0], Self.version2.workspaces[3]]

        #expect(plain.withoutThisMacsSessions() == (plain, false))
    }

    @Test func fileOfAnOlderLayoutIsReadWithoutThisMacsSessionsAndCopiedFirst() throws {
        let data = try write(Self.version2)
        let loaded = try FileLayoutStore(file: file).load()

        #expect(loaded?.workspaces.map(\.id) == [1, 3, 4])
        #expect(try Data(contentsOf: copy) == data)
        // The file itself is left as it is until the next save.
        #expect(try Data(contentsOf: file) == data)

        // The same file read again is not copied again.
        _ = try FileLayoutStore(file: file).load()

        #expect(!FileManager.default.fileExists(atPath: FileLayoutStore.copy(1, of: file).path))

        // An older Zutto wrote the file again, with other sessions of this Mac: a
        // further copy, the first kept as it was; read once more, nothing new.
        var later = Self.version2

        later.workspaces.removeFirst()

        let laterData = try write(later)

        _ = try FileLayoutStore(file: file).load()
        _ = try FileLayoutStore(file: file).load()

        #expect(try Data(contentsOf: copy) == data)
        #expect(try Data(contentsOf: FileLayoutStore.copy(1, of: file)) == laterData)
        #expect(!FileManager.default.fileExists(atPath: FileLayoutStore.copy(2, of: file).path))
        #expect(FileLayoutStore.copy(1, of: file).lastPathComponent == "layout.json.v2.1")
    }

    /// No tab of this Mac's is dropped without a copy: when none can be written,
    /// nothing is read, and the file is left alone.
    @Test func fileThatCannotBeCopiedIsLeftAlone() throws {
        let data = try write(Self.version2)
        let folder = file.deletingLastPathComponent()

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)

        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        }

        #expect(throws: LayoutError.self) {
            try FileLayoutStore(file: self.file).load()
        }

        #expect(try Data(contentsOf: file) == data)
        #expect(!FileManager.default.fileExists(atPath: copy.path))
    }

    @Test func layoutWithNothingOfThisMacsSessionsIsNotCopied() throws {
        var plain = Self.version2

        plain.workspaces = [Self.version2.workspaces[0], Self.version2.workspaces[3]]
        _ = try write(plain)

        #expect(try FileLayoutStore(file: file).load() == plain)
        #expect(!FileManager.default.fileExists(atPath: copy.path))
    }

    // MARK: The catalog's view

    /// A window that mirrors the catalog keeps what is selected in it by the
    /// catalog's ids, in a file of version 2; a fresh window with that layout shows the
    /// catalog as it was, once the catalog is there.
    @Test func catalogsViewGoesRoundTheFileAndComesBack() throws {
        var state = CatalogWindowSamples.mirrored(CatalogWindowSamples.twoWorkspaces())

        // The second workspace selected, and the first one's second tab.
        state.selection = state.workspaces[1].id
        state.workspaces[0].selectedTab = state.workspaces[0].tabs.last?.id

        let layout = state.layout
        let view = try #require(layout.catalogs?.first)

        #expect(layout.version == SavedLayout.versionWithMachines)
        #expect(layout.workspaces.isEmpty)
        #expect(layout.selection == nil)
        #expect(view.machine == nil)
        #expect(view.selection == CatalogWindowSamples.otherWorkspaceID)
        #expect(view.selectedTabs?[CatalogSamples.workspaceID] == CatalogWindowSamples.testID)
        #expect(view.selectedTabs?[CatalogWindowSamples.otherWorkspaceID] == CatalogWindowSamples.shellID)

        let read = try JSONDecoder().decode(SavedLayout.self, from: JSONEncoder().encode(layout))

        #expect(read == layout)

        var fresh = CatalogWindowSamples.connected()

        fresh.layoutPhase = .idle
        workspacesReduce(state: &fresh, action: .layout(.loaded(read)))

        #expect(fresh.savedCatalogViews == [view])

        workspacesReduce(state: &fresh, action: .catalog(.told(.thisMac, .snapshot(CatalogWindowSamples.twoWorkspaces()))))

        #expect(fresh.savedCatalogViews.isEmpty)
        #expect(fresh.selectedWorkspace?.catalog?.workspace == CatalogWindowSamples.otherWorkspaceID)
        #expect(fresh.workspaces[0].selectedTab.flatMap { fresh.workspaces[0].tabs[id: $0] }?.relay?.session?.name == CatalogWindowSamples.testID)
        #expect(fresh.layout.catalogs == layout.catalogs)
    }

    /// What the person had seen of a tab's program comes back with its session.
    @Test func seenOutcomeComesBackByTheSessionsID() {
        var state = CatalogWindowSamples.connected()
        let session = CatalogSamples.sessionID

        state.layoutPhase = .idle
        workspacesReduce(state: &state, action: .layout(.loaded(SavedLayout(catalogs: [SavedCatalogView(seen: [session: "done"])]))))
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(CatalogSamples.catalog(revision: 3)))))

        let tab = state.workspaces.flatMap(\.tabs).first { $0.relay?.session?.name == session }

        #expect(tab?.relay?.outcomeSeenBefore == .done)
    }

    /// A catalog's tab saved while it attaches again keeps what the person had seen
    /// of its program: its status is the agent's, kept through the attach.
    @Test func seenOutcomeIsSavedWhileTheTabAttaches() {
        var state = CatalogWindowSamples.mirrored()
        let session = CatalogSamples.sessionID
        let done = CatalogEvent.status([session: [CatalogProgramStatus(id: "", state: "done", app: "claude-code")]])

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, done)))
        state.workspaces[0].tabs[0].outcomeWasSeen = true
        state.workspaces[0].tabs[0].relay?.phase = .rejoining

        #expect(state.layout.catalogs?.first?.seen == [session: "done"])
    }

    /// A view the window has not shown yet, its agent not reached, is kept as the
    /// layout brought it.
    @Test func viewOfACatalogNotShownYetIsKeptAsItWas() {
        var state = CatalogWindowSamples.connected()
        let view = SavedCatalogView(selection: "W", selectedTabs: ["W": "S"])

        state.layoutPhase = .idle
        workspacesReduce(state: &state, action: .layout(.loaded(SavedLayout(catalogs: [view]))))

        #expect(state.layout.catalogs == [view])
        #expect(state.layout.version == SavedLayout.versionWithMachines)
    }

    /// This Mac's workspaces of the old view are set aside while the window shows
    /// the catalog, and kept in the layout as they were.
    @Test func oldViewWorkspacesAreSetAsideAndKeptWithTheCatalog() {
        var state = WorkspacesState()

        state.config = Config(values: ["background-sessions": ["true"]])
        workspacesReduce(state: &state, action: .windowAppeared)

        let upgraded = Self.version2.withoutThisMacsSessions().layout

        workspacesReduce(state: &state, action: .layout(.loaded(upgraded)))

        // The Linux workspace is of a version before that machine's catalog: gone.
        #expect(state.workspaces.isEmpty)
        #expect(state.setAside == [upgraded.workspaces[0], upgraded.workspaces[1]])
        #expect(Array(state.layout.workspaces.prefix(2)) == state.setAside)
        #expect(state.layout.workspaces.map(\.id) == [1, 3])
        #expect(state.createdCount == 4)

        // The sidebar says where they went, until the person dismisses it.
        #expect(state.showsSetAsideNote)

        expect(.setAsideNoteDismissed, on: &state) {
            $0.showsSetAsideNote = false
        }
    }

    /// With the setting off, the old view is as before: this Mac's workspaces come
    /// back, nothing is set aside, and the layout is written as it was read.
    @Test func oldViewIsUnchangedWithoutTheSetting() {
        var state = WorkspacesState()
        let layout = SavedLayout(
            workspaces: [
                Workspace.sample(id: 1, tabs: [1, 2], selected: 2).saved(withDirectories: true),
                Workspace.sample(id: 2, tabs: [1], selected: 1).saved(withDirectories: true),
            ],
            selection: 2,
            createdCount: 2
        )

        state.config = .inAppView
        workspacesReduce(state: &state, action: .windowAppeared)
        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.workspaces.map(\.id) == [1, 2])
        #expect(state.workspaces.allSatisfy { $0.tabs.allSatisfy { $0.relay == nil } })
        #expect(state.setAside.isEmpty)
        #expect(!state.showsSetAsideNote)
        #expect(state.catalog.machines.isEmpty)
        #expect(state.layout == layout)
    }

    // MARK: Beside other machines, and with the setting off

    private static let playground = Workspace.sample(id: 3, tabs: [1], selected: 1, machine: "Playground").saved(withDirectories: true)

    /// A file with the old view, a Linux workspace and a catalog's view, read by a
    /// window without the setting: the old view as it was, the Linux workspace, of a
    /// version before that machine's catalog, gone, and the catalog's view kept for
    /// the next launch with it.
    @Test func catalogsViewIsKeptByAWindowOfTheOldView() {
        var state = WorkspacesState()
        let view = SavedCatalogView(selection: "W", selectedTabs: ["W": "S"])
        let layout = SavedLayout(
            version: SavedLayout.versionWithMachines,
            workspaces: [Workspace.sample(id: 1, tabs: [1], selected: 1).saved(withDirectories: true), Self.playground],
            selection: 1,
            createdCount: 3,
            catalogs: [view]
        )

        state.config = .inAppView
        workspacesReduce(state: &state, action: .windowAppeared)
        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.selection == 1)
        #expect(state.setAside.isEmpty)
        #expect(state.layout.workspaces == [layout.workspaces[0]])
        #expect(state.layout.catalogs == [view])
    }

    /// The catalog's workspace that was selected is selected again, and a Linux
    /// workspace of a version before that machine's catalog is gone, also one that
    /// was selected.
    @Test(arguments: [true, false])
    func selectionComesBackWithoutAnOldLinuxWorkspace(wasTheCatalogs: Bool) {
        var state = CatalogWindowSamples.connected()
        let view = SavedCatalogView(selection: wasTheCatalogs ? CatalogWindowSamples.otherWorkspaceID : nil)
        let layout = SavedLayout(
            version: SavedLayout.versionWithMachines,
            workspaces: [Self.playground],
            selection: wasTheCatalogs ? nil : 3,
            createdCount: 3,
            catalogs: [view]
        )

        state.layoutPhase = .idle
        workspacesReduce(state: &state, action: .layout(.loaded(layout)))
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(CatalogWindowSamples.twoWorkspaces()))))

        if wasTheCatalogs {
            #expect(state.selectedWorkspace?.catalog?.workspace == CatalogWindowSamples.otherWorkspaceID)
        } else {
            #expect(state.selectedWorkspace?.catalog != nil)
        }

        #expect(state.workspaces.allSatisfy { $0.machine == nil })
    }
}
