//
//  LayoutVersion3Tests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Layout version 3 (0.6): how the window shows this Mac's catalog, kept by the
/// catalog's ids, beside the workspaces of other machines and this Mac's of the old
/// view, unchanged; and a layout of an older version read without this Mac's tabs
/// that ran in sessions, which the catalog does not take over, with a copy of the
/// file kept beside it.
@MainActor
final class LayoutVersion3Tests {
    private let folder: TemporaryFolder
    private let file: URL

    init() throws {
        folder = try TemporaryFolder()
        file = folder.url.appending(path: "Hangar/layout.json")
    }

    private static let session = SavedSession(id: "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7081", folder: "hangar")

    /// A layout of version 2: an old-view workspace and a workspace of relay tabs on
    /// this Mac, one with both, and one on a Linux machine.
    private static let version2 = SavedLayout(
        version: SavedLayout.versionWithMachines,
        workspaces: [
            SavedWorkspace(id: 1, name: "Old view", tabs: [SavedTab(number: 1, directory: "/tmp")], createdTabCount: 1),
            SavedWorkspace(id: 2, name: "Relay", tabs: [SavedTab(number: 1, session: session)], createdTabCount: 1),
            SavedWorkspace(id: 3, tabs: [SavedTab(number: 1, session: session), SavedTab(number: 2)], selectedTab: 1, createdTabCount: 2),
            SavedWorkspace(id: 4, machine: "Playground", tabs: [SavedTab(number: 1, session: SavedSession(id: session.id, folder: "hangar", machine: "Playground"))], createdTabCount: 1),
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

        // A copy that is there is the older, and is kept.
        var later = Self.version2

        later.workspaces.removeFirst()
        _ = try write(later)
        _ = try FileLayoutStore(file: file).load()

        #expect(try Data(contentsOf: copy) == data)
    }

    @Test func layoutWithNothingOfThisMacsSessionsIsNotCopied() throws {
        var plain = Self.version2

        plain.workspaces = [Self.version2.workspaces[0], Self.version2.workspaces[3]]
        _ = try write(plain)

        #expect(try FileLayoutStore(file: file).load() == plain)
        #expect(!FileManager.default.fileExists(atPath: copy.path))
    }

    // MARK: Version 3

    /// A window that mirrors the catalog keeps what is selected in it by the
    /// catalog's ids, as version 3; a fresh window with that layout shows the
    /// catalog as it was, once the catalog is there.
    @Test func catalogsViewGoesRoundTheFileAndComesBack() throws {
        var state = CatalogWindowSamples.mirrored(CatalogWindowSamples.twoWorkspaces())

        // The second workspace selected, and the first one's second tab.
        state.selection = state.workspaces[1].id
        state.workspaces[0].selectedTab = state.workspaces[0].tabs.last?.id

        let layout = state.layout
        let view = try #require(layout.catalogs?.first)

        #expect(layout.version == SavedLayout.versionWithCatalogs)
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

    /// A view the window has not shown yet, its agent not reached, is kept as the
    /// layout brought it.
    @Test func viewOfACatalogNotShownYetIsKeptAsItWas() {
        var state = CatalogWindowSamples.connected()
        let view = SavedCatalogView(selection: "W", selectedTabs: ["W": "S"])

        state.layoutPhase = .idle
        workspacesReduce(state: &state, action: .layout(.loaded(SavedLayout(catalogs: [view]))))

        #expect(state.layout.catalogs == [view])
        #expect(state.layout.version == SavedLayout.versionWithCatalogs)
    }

    /// This Mac's workspaces of the old view are set aside while the window shows
    /// the catalog, and kept in the layout as they were.
    @Test func oldViewWorkspacesAreSetAsideAndKeptWithTheCatalog() {
        var state = WorkspacesState()

        state.config = Config(values: ["experimental-relay": ["true"]])
        workspacesReduce(state: &state, action: .windowAppeared)

        let upgraded = Self.version2.withoutThisMacsSessions().layout

        workspacesReduce(state: &state, action: .layout(.loaded(upgraded)))

        #expect(state.workspaces.map(\.machine) == ["Playground"])
        #expect(state.setAside == [upgraded.workspaces[0], upgraded.workspaces[1]])
        #expect(Array(state.layout.workspaces.prefix(2)) == state.setAside)
        #expect(state.layout.workspaces.map(\.id) == [1, 3, 4])
        #expect(state.createdCount == 4)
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

        workspacesReduce(state: &state, action: .windowAppeared)
        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.workspaces.map(\.id) == [1, 2])
        #expect(state.workspaces.allSatisfy { $0.tabs.allSatisfy { $0.relay == nil } })
        #expect(state.setAside.isEmpty)
        #expect(state.catalog.machines.isEmpty)
        #expect(state.layout == layout)
    }
}
