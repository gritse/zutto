//
//  CatalogRandomChangesTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Thousands of random changes to the workspaces and folders, applied as the agent does
/// and followed by a subscriber that knows only the events, as lines of JSON. What they
/// mean is checked against lists of ids (`CatalogOrderModel`).
struct CatalogRandomChangesTests {
    private typealias T = CatalogBench

    @Test func whoFollowsHasTheAgentsOrder() {
        var agent = Catalog(id: CatalogSamples.catalogID)
        var follower = agent
        var model = CatalogOrderModel()
        var changes = 0

        for step in 0..<4000 {
            let before = agent
            let request = Self.request(to: agent, step: step)
            let (reply, events) = agent.apply(request, socketFolder: T.folder)
            let isApplied = model.apply(request)
            let failure = Comment(rawValue: "step \(step): \(CatalogSamples.line(request)) to \(CatalogSamples.line(before))")

            for event in events {
                let told = CatalogSamples.read(CatalogEvent.self, CatalogSamples.line(event))
                let isFollowed = told.map { follower.follow($0) }

                #expect(isFollowed == true, failure)
                T.expectPlaced(event, in: agent)
            }

            changes += events.count

            #expect(follower == agent, failure)
            #expect(CatalogOrderModel(agent) == model, failure)
            #expect((reply.status == SessionExitStatus.done) == isApplied, failure)
            #expect(isApplied || agent == before, failure)

            guard follower == agent, CatalogOrderModel(agent) == model else {
                return
            }

            if step.isMultiple(of: 50) {
                Self.expectSnapshotIsTheSame(agent)
                T.expectFoldersHold(in: agent)
            }
        }

        #expect(changes > 1500)
    }

    /// One who comes late, and an agent that starts again, have the same catalog.
    private static func expectSnapshotIsTheSame(_ agent: Catalog) {
        var late = Catalog(id: "")
        let snapshot = CatalogSamples.read(CatalogEvent.self, CatalogSamples.line(CatalogEvent.snapshot(agent)))
        let isFollowed = snapshot.map { late.follow($0) }

        #expect(isFollowed == true)
        #expect(late == agent)
        #expect(CatalogSamples.read(Catalog.self, CatalogSamples.line(agent)) == agent)
    }

    /// Any request about a workspace or a folder, also one that is refused, as a folder
    /// moved into itself. There are at most 20 workspaces and 10 folders.
    private static func request(to catalog: Catalog, step: Int) -> CatalogRequest {
        let folder = catalog.folders.randomElement()?.id
        let workspace = catalog.workspaces.randomElement()?.id
        let parent = Bool.random() ? catalog.folders.randomElement()?.id : nil
        let index = Int.random(in: -1...8)
        let new = UUID().uuidString

        switch (Int.random(in: 0..<12), workspace, folder) {
        case (0, _, _) where catalog.workspaces.count < 20, (_, nil, _):
            return .create(id: step, CatalogWorkspace(id: new, number: step, folder: parent), at: Bool.random() ? index : nil)

        case (1, _, _) where catalog.folders.count < 10, (_, _, nil):
            return .create(id: step, folder: CatalogFolder(id: new, name: "\(step)", folder: parent), at: Bool.random() ? index : nil)

        case (2, _, let folder?) where catalog.folders.count > 6:
            return .close(id: step, folder: folder)

        case (3, let workspace?, _) where catalog.workspaces.count > 12:
            return .close(id: step, workspace: workspace)

        case (4, _, let folder?):
            return .rename(id: step, folder: folder, to: "\(step)")

        case (5...6, _, let folder?):
            return .move(id: step, folder: folder, into: parent, to: index)

        case (7, _, let folder?):
            return .move(id: step, folder: folder, to: index)

        case (8, let workspace?, _):
            return .move(id: step, workspace: workspace, to: index)

        case (_, let workspace?, _):
            return .move(id: step, workspace: workspace, into: parent, to: index)
        }
    }
}
