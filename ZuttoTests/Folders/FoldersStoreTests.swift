//
//  FoldersStoreTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Two windows on one fake agent that keeps a catalog with folders and answers as an
/// agent does: a folder one makes, and a workspace it moves into it, by its menu or by a
/// drag, the other shows too, and so a folder one moves among the others; two that move
/// one workspace, or the folders, at once end alike; which folders are collapsed is
/// each window's own.
@MainActor
struct FoldersStoreTests {
    private typealias S = CatalogWindowSamples

    private static let spareID = "7E0F1A2B-3C4D-4E5F-8A6B-000000000003"

    private let agent = FakeAgentChannel(catalog: S.withFolders())
    private let first: WorkspacesStore
    private let second: WorkspacesStore

    init() {
        first = Self.window(on: agent)
        second = Self.window(on: agent.joined())
    }

    private static func window(on agent: FakeAgentChannel) -> WorkspacesStore {
        let store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(config: Config(values: ["background-sessions": ["true"]])),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: agent,
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            catalogTimes: CatalogHandler.Times(pause: .milliseconds(10), tries: 3),
            reattachWait: .milliseconds(10),
            searchDelay: nil
        )

        store.send(.config(.appearanceChanged(isDark: false)))
        store.send(.windowAppeared)

        return store
    }

    private func mirrored() async {
        for store in [first, second] {
            await waitUntil(timeout: .seconds(30)) { store.state.workspaces.count == 4 && store.state.catalog.machines[.thisMac]?.phase == .ready }
        }
    }

    private func settled() async {
        for store in [first, second] {
            await waitUntil(timeout: .seconds(30)) { store.state.catalog.machines[.thisMac]?.pending.isEmpty == true }
        }
    }

    private func quit() {
        first.send(.appWillQuit)
        second.send(.appWillQuit)
    }

    /// The catalog's workspaces as a window shows them: each name with its folder's.
    private static func shown(_ store: WorkspacesStore) -> [String] {
        store.state.workspaces.map { workspace in
            let folder = workspace.folder.flatMap { id in store.state.folders.first { $0.id.folder == id }?.name }

            return [folder, workspace.name].compactMap(\.self).joined(separator: "/")
        }
    }

    @Test func aFolderOneWindowMakesTheOtherShowsWithItsWorkspace() async {
        await mirrored()

        first.send(.workspace(2, .moveToNewFolderRequested))
        first.send(.newFolderNamed("Ops"))

        await settled()
        await waitUntil(timeout: .seconds(30)) { second.state.folders.count == 3 }

        #expect(Self.shown(first) == ["Work", "Infra/Play", "Infra/Build", "Ops/Lab"])
        #expect(Self.shown(second) == Self.shown(first))

        quit()
    }

    @Test func whichFoldersAreCollapsedIsEachWindowsOwn() async {
        await mirrored()

        let infra = WorkspaceFolder.ID(machine: .thisMac, folder: S.infraID)

        // Lab, which neither window has selected: the selected workspace moved into a
        // collapsed folder would expand it.
        first.send(.folder(infra, .setExpanded(false)))
        second.send(.workspace(2, .moveToFolder(S.infraID)))

        await settled()
        await waitUntil(timeout: .seconds(30)) { first.state.workspaces.contains { $0.name == "Lab" && $0.folder == S.infraID } }

        #expect(first.state.collapsedFolders == [infra])
        #expect(second.state.collapsedFolders.isEmpty)
        #expect(Self.shown(first) == Self.shown(second))

        quit()
    }

    /// A workspace dragged into a folder in one window is there in the other, at the
    /// same place.
    @Test func aDragInOneWindowIsInTheOther() async {
        await mirrored()

        first.send(.moveWorkspaces([2], before: 4, folder: S.infraID))

        await settled()
        await waitUntil(timeout: .seconds(30)) { Self.shown(second) == Self.shown(first) }

        #expect(Self.shown(first) == ["Work", "Infra/Play", "Infra/Lab", "Infra/Build"])
        #expect(Self.shown(second) == Self.shown(first))

        quit()
    }

    /// Both windows drag one workspace into different folders: both end as the agent
    /// applied the two moves.
    @Test func twoWindowsDraggingOneWorkspaceEndAlike() async {
        await mirrored()

        let empty = WorkspaceFolder.ID(machine: .thisMac, folder: S.emptyFolderID)

        first.send(.moveWorkspaces([2], before: nil, folder: S.infraID))
        second.send(.dropWorkspaces([2], on: empty))

        await settled()
        await waitUntil(timeout: .seconds(30)) { Self.shown(second) == Self.shown(first) }

        #expect(Self.shown(first) == Self.shown(second))
        #expect(Self.shown(first).filter { $0.hasSuffix("/Lab") }.count == 1)

        quit()
    }

    /// A move into a folder the other window deleted first is refused: the window
    /// subscribes again and ends as the agent has it, the workspace loose.
    @Test func aDragIntoAFolderTheOtherWindowDeletedEndsAsTheAgentHasIt() async {
        await mirrored()

        let empty = WorkspaceFolder.ID(machine: .thisMac, folder: S.emptyFolderID)

        second.send(.folder(empty, .delete))
        first.send(.dropWorkspaces([2], on: empty))

        await settled()
        await waitUntil(timeout: .seconds(30)) { first.state.folders.count == 1 && Self.shown(second) == Self.shown(first) }

        let moved = agent.sent.filter { $0.ask == CatalogRequest.moveWord && $0.workspace == S.labID }

        #expect(moved.map(\.folder) == [S.emptyFolderID])
        #expect(Self.shown(first) == ["Work", "Lab", "Infra/Play", "Infra/Build"])
        #expect(Self.shown(second) == Self.shown(first))

        quit()
    }

    /// A folder dragged in one window, and one moved by its menu, stand there in the
    /// other too.
    @Test func aFolderMovedInOneWindowIsMovedInTheOther() async {
        await mirrored()

        let infra = WorkspaceFolder.ID(machine: .thisMac, folder: S.infraID)
        let empty = WorkspaceFolder.ID(machine: .thisMac, folder: S.emptyFolderID)

        first.send(.dropFolder(empty, before: .folder(infra)))

        await settled()
        await waitUntil(timeout: .seconds(30)) { second.state.folders.map(\.id) == [empty, infra] }

        #expect(first.state.folders.map(\.id) == [empty, infra])

        second.send(.folder(empty, .moveDown(.menu)))

        await settled()
        await waitUntil(timeout: .seconds(30)) { first.state.folders.map(\.id) == [infra, empty] }

        #expect(second.state.folders.map(\.id) == [infra, empty])
        #expect(Self.shown(first) == ["Work", "Lab", "Infra/Play", "Infra/Build"])
        #expect(Self.shown(second) == Self.shown(first))

        quit()
    }

    /// Both windows move the folders at once, each its own way, Infra to the end in
    /// one and Spare up in the other: two moves are asked, and both end as the agent
    /// applied them.
    @Test func twoWindowsMovingTheFoldersEndAlike() async {
        var catalog = S.withFolders()

        catalog.items.append(.folder(CatalogFolder(id: Self.spareID, name: "Spare")))

        let agent = FakeAgentChannel(catalog: catalog)
        let other = agent.joined()
        let windows = [Self.window(on: agent), Self.window(on: other)]

        for store in windows {
            await waitUntil(timeout: .seconds(30)) { store.state.folders.count == 3 && store.state.catalog.machines[.thisMac]?.phase == .ready }
        }

        windows[0].send(.dropFolder(WorkspaceFolder.ID(machine: .thisMac, folder: S.infraID), before: nil))
        windows[1].send(.folder(WorkspaceFolder.ID(machine: .thisMac, folder: Self.spareID), .moveUp(.menu)))

        for store in windows {
            await waitUntil(timeout: .seconds(30)) { store.state.catalog.machines[.thisMac]?.pending.isEmpty == true }
        }

        let order = agent.catalog?.folders.map(\.id) ?? []

        for store in windows {
            await waitUntil(timeout: .seconds(30)) { store.state.folders.map(\.id.folder) == order }
        }

        let moves = (agent.sent + other.sent).filter { $0.ask == CatalogRequest.moveWord && $0.workspace == nil }

        #expect(moves.count == 2)
        #expect(Set(moves.compactMap(\.folder)) == [S.infraID, Self.spareID])
        #expect(Set(order) == [S.infraID, S.emptyFolderID, Self.spareID])
        #expect(windows[0].state.folders.map(\.id.folder) == order)
        #expect(windows[1].state.folders.map(\.id.folder) == order)

        for store in windows {
            store.send(.appWillQuit)
        }

        quit()
    }
}
