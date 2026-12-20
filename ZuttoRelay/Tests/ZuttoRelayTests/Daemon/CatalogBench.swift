//
//  CatalogBench.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A catalog to change, which the tests of applying and keeping share: two
/// workspaces, A and B, and three sessions, two in A with one of B's between them,
/// the same with a split of A's two (`withSplit`), and the same with folders
/// (`withFolders`). Every change made through it is checked against a subscriber:
/// one that follows the events from the catalog before has the catalog after.
enum CatalogBench {
    static let a = "0A000000-0000-4000-8000-00000000000A"
    static let b = "0B000000-0000-4000-8000-00000000000B"
    static let a1 = "1A000000-0000-4000-8000-0000000000A1"
    static let a2 = "2A000000-0000-4000-8000-0000000000A2"
    static let b1 = "1B000000-0000-4000-8000-0000000000B1"
    static let new = "3C000000-0000-4000-8000-0000000000C3"
    static let split = "5D000000-0000-4000-8000-0000000000D5"
    static let c = "0C000000-0000-4000-8000-00000000000C"
    static let d = "0D000000-0000-4000-8000-00000000000D"
    static let f = "7F000000-0000-4000-8000-0000000000F7"
    static let g = "7E000000-0000-4000-8000-0000000000E7"

    static let folder = CatalogSamples.socketFolder

    static var start: Catalog {
        Catalog(
            id: CatalogSamples.catalogID,
            revision: 5,
            workspaces: [CatalogWorkspace(id: a, number: 1), CatalogWorkspace(id: b, number: 2, name: "B")],
            sessions: [session(a1, in: a), session(b1, in: b), session(a2, in: a)]
        )
    }

    /// The start with A's two sessions side by side, a1 on the left.
    static var withSplit: Catalog {
        var catalog = start

        catalog.splits = [CatalogSplit(id: split, layout: side(a1, a2))]

        return catalog
    }

    /// The start with two more workspaces and two folders, F and the empty G: A, B
    /// in F, C, and D in F, in that order among all of them, so that the loose ones
    /// are A and C and F's are B and D.
    static var withFolders: Catalog {
        var catalog = start

        catalog.folders = [CatalogFolder(id: f, name: "F"), CatalogFolder(id: g, name: "G")]
        catalog.workspaces = [
            CatalogWorkspace(id: a, number: 1),
            CatalogWorkspace(id: b, number: 2, name: "B", folder: f),
            CatalogWorkspace(id: c, number: 3),
            CatalogWorkspace(id: d, number: 4, folder: f),
        ]

        return catalog
    }

    /// The ids of the workspaces of a folder, or the loose ones, in their order.
    static func order(inFolder folder: String?, _ catalog: Catalog) -> [String] {
        catalog.workspaces(in: folder).map(\.id)
    }

    /// Two panes side by side, the first taking `ratio` of the room.
    static func side(_ first: String, _ second: String, ratio: Double = 0.5) -> CatalogSplitNode {
        .split(axis: .horizontal, ratio: ratio, first: .pane(session: first), second: .pane(session: second))
    }

    /// Sessions in a row, each split off the rest: the deepest layout of so many
    /// panes.
    static func chain(_ sessions: [String]) -> CatalogSplitNode {
        guard sessions.count > 1 else {
            return .pane(session: sessions.first ?? "")
        }

        return .split(axis: .vertical, ratio: 0.5, first: .pane(session: sessions[0]), second: chain(Array(sessions.dropFirst())))
    }

    static func session(_ id: String, in workspace: String?, state: CatalogSessionState = .running) -> CatalogSession {
        CatalogSession(id: id, socket: folder + "/" + id, workspace: workspace, state: state)
    }

    /// The ids of the sessions of a workspace, or of none, in their order.
    static func order(in workspace: String?, _ catalog: Catalog) -> [String] {
        catalog.sessions(in: workspace).map(\.id)
    }

    /// Applies a request to a catalog, and checks the subscriber.
    static func applying(_ request: CatalogRequest, to catalog: Catalog = start) -> (catalog: Catalog, reply: CatalogReply, events: [CatalogEvent]) {
        var applied = catalog
        let (reply, events) = applied.apply(request, socketFolder: folder)

        expectFollowed(events, from: catalog, to: applied)

        if reply.status != SessionExitStatus.done {
            #expect(applied == catalog)
            #expect(events.isEmpty)
        }

        return (applied, reply, events)
    }

    /// Makes a change the agent makes by itself, and checks the subscriber.
    static func keeping(_ catalog: Catalog = start, _ change: (inout Catalog) -> CatalogEvent?) -> (catalog: Catalog, event: CatalogEvent?) {
        var kept = catalog
        let event = change(&kept)

        expectFollowed(event.map { [$0] } ?? [], from: catalog, to: kept)

        return (kept, event)
    }

    /// Checks that following the events from one catalog comes to the other, one
    /// revision for each.
    static func expectFollowed(_ events: [CatalogEvent], from before: Catalog, to after: Catalog) {
        var followed = before

        for event in events {
            let isFollowed = followed.follow(event)

            #expect(isFollowed)
            expectPlaced(event, in: followed)
        }

        #expect(followed == after)
        #expect(after.revision == before.revision + events.count)

        expectSplitsHold(in: after)
        expectFoldersHold(in: after)
    }

    /// Checks that a workspace an event added or moved is where its `index` says,
    /// among the workspaces of its folder, or the loose ones.
    static func expectPlaced(_ event: CatalogEvent, in catalog: Catalog) {
        guard [CatalogEvent.workspaceAddedWord, CatalogEvent.workspaceMovedWord].contains(event.event), let workspace = event.workspace else {
            return
        }

        let siblings = catalog.workspaces(in: workspace.folder)
        let index = event.index ?? -1

        #expect(siblings.indices.contains(index) && siblings[index].id == workspace.id)
    }

    /// Checks what is true of every folder of a catalog: ids that are UUIDs, each
    /// once, names that are not empty and not over the limit, no more than the most
    /// folders, and every workspace's folder one the catalog has.
    static func expectFoldersHold(in catalog: Catalog) {
        let ids = catalog.folders.map(\.id)

        #expect(Set(ids).count == ids.count)
        #expect(ids.allSatisfy { UUID(uuidString: $0)?.uuidString == $0 })
        #expect(catalog.folders.allSatisfy { !$0.name.isEmpty && $0.name.utf8.count <= CatalogLimits.textBytes })
        #expect(catalog.folders.count <= CatalogLimits.folders)
        #expect(catalog.workspaces.allSatisfy { $0.folder.map { Set(ids).contains($0) } ?? true })
    }

    /// Checks what is true of every split of a catalog: each leaf a session it has,
    /// no session a leaf twice, in one split or in two, 2 to the most panes, all of
    /// them in one workspace, and every ratio as the catalog keeps it.
    static func expectSplitsHold(in catalog: Catalog) {
        let leaves = catalog.splits.flatMap(\.sessions)

        #expect(Set(leaves).count == leaves.count)

        for split in catalog.splits {
            let workspaces = Set(split.sessions.map { catalog.session($0)?.workspace })

            #expect(split.sessions.allSatisfy { catalog.session($0) != nil })
            #expect((2...CatalogLimits.splitPanes).contains(split.sessions.count))
            #expect(workspaces.count == 1 && !workspaces.contains(nil))
            #expect(split.layout == split.layout.kept)
            #expect(ratios(of: split.layout).allSatisfy { CatalogSplitNode.ratios.contains($0) })
        }
    }

    private static func ratios(of node: CatalogSplitNode) -> [Double] {
        switch node {
        case .pane:
            []

        case .split(_, let ratio, let first, let second):
            [ratio] + ratios(of: first) + ratios(of: second)
        }
    }
}
