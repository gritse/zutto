//
//  WorkspacesCatalogEditingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the person changes of a catalog's workspaces: each change is asked of the
/// agent and shown at once, as the mirror of the catalog with it shows it.
///
/// The window shows "Work" (1) with "build" (1, 1), in front, and "test" (1, 2), and
/// "Play" (2) with "shell" (2, 1).
struct WorkspacesCatalogEditingTests {
    private static let work = CatalogSamples.workspaceID
    private static let play = CatalogWindowSamples.otherWorkspaceID
    private static let star = WorkspaceIconChoice(symbol: "star")!

    private static func mirrored(_ catalog: Catalog = CatalogWindowSamples.twoWorkspaces()) -> WorkspacesState {
        CatalogWindowSamples.mirrored(catalog)
    }

    /// A change to the folders alone is asked and laid over the catalog; asked
    /// again, it changes nothing, and is not.
    @Test func aChangeToTheFoldersAloneIsAsked() {
        var state = Self.mirrored()
        let create = CatalogRequest.create(id: 2, folder: CatalogSamples.folder)

        let effects = state.askForChanges([{ .create(id: $0, folder: CatalogSamples.folder) }], on: .thisMac)
        let again = state.askForChanges([{ .create(id: $0, folder: CatalogSamples.folder) }], on: .thisMac)

        #expect(CatalogWindowSamples.sent(effects) == [create])
        #expect(CatalogWindowSamples.sent(again).isEmpty)
        #expect(state.catalog.machines[.thisMac]?.view?.folders == [CatalogSamples.folder])
    }

    /// So is a workspace that only passes a folder, which leaves the workspaces and the
    /// folders each in the order they had.
    @Test func aWorkspaceThatOnlyPassesAFolderIsAsked() throws {
        var state = Self.mirrored(CatalogWindowSamples.withFolders())
        let before = try #require(state.catalog.machines[.thisMac]?.view)
        let effects = state.askForChanges([{ .move(id: $0, workspace: CatalogWindowSamples.labID, to: 2) }], on: .thisMac)
        let view = try #require(state.catalog.machines[.thisMac]?.view)

        #expect(CatalogWindowSamples.sent(effects) == [.move(id: 2, workspace: CatalogWindowSamples.labID, to: 2)])
        #expect(view.workspaces == before.workspaces)
        #expect(view.folders == before.folders)
        #expect(view.items != before.items)
    }

    @Test func renamingAWorkspaceAsksTheAgentAndShowsTheNameAtOnce() {
        var state = Self.mirrored()
        let rename = CatalogRequest.rename(id: 2, workspace: Self.work, to: "Elsewhere")

        expect(.workspace(1, .rename("  Elsewhere ")), on: &state, effects: [.catalog(.send(.thisMac, rename))]) {
            CatalogWindowSamples.asked(rename, in: &$0)
            $0.workspaces[0].name = "Elsewhere"
        }
    }

    @Test func anEmptyNameAsksForNone() {
        var state = Self.mirrored()
        let rename = CatalogRequest.rename(id: 2, workspace: Self.work, to: nil)

        expect(.workspace(1, .rename(" ")), on: &state, effects: [.catalog(.send(.thisMac, rename))]) {
            CatalogWindowSamples.asked(rename, in: &$0)
            $0.workspaces[0].name = nil
        }
    }

    /// The agent refuses a name over 256 bytes: the window cuts it there, between
    /// characters, a flag of two scalars too, and without the blanks the cut leaves.
    @Test func aLongNameIsCutToWhatTheAgentTakes() {
        var state = Self.mirrored()
        let kept = String(repeating: "a", count: 250)
        let rename = CatalogRequest.rename(id: 2, workspace: Self.work, to: kept)

        expect(.workspace(1, .rename(kept + "  🇵🇱x")), on: &state, effects: [.catalog(.send(.thisMac, rename))]) {
            CatalogWindowSamples.asked(rename, in: &$0)
            $0.workspaces[0].name = kept
        }
    }

    /// A name whose first character alone is longer than the agent takes, here a
    /// family of four with 130 accents on it, is not asked: it would take the name
    /// away.
    @Test func aNameNothingOfWhichFitsIsNotAsked() {
        var state = Self.mirrored()
        let family = "👩‍👩‍👧‍👦" + String(repeating: "\u{301}", count: 130)

        #expect(family.count == 1)

        expect(.workspace(1, .rename(family)), on: &state)
    }

    @Test func pickingAnIconSetsTheIconAlone() {
        var state = Self.mirrored()
        let set = CatalogRequest.set(id: 2, workspace: Self.work, icon: "star")

        expect(.workspace(1, .iconPicked(Self.star)), on: &state, effects: [.catalog(.send(.thisMac, set))]) {
            CatalogWindowSamples.asked(set, in: &$0)
            $0.workspaces[0].icon = Self.star
        }
    }

    @Test func pickingNoColourClearsTheColour() {
        var state = Self.mirrored()
        let set = CatalogRequest.set(id: 2, workspace: Self.work, clear: [CatalogRequest.colorField])

        expect(.workspace(1, .colorPicked(nil)), on: &state, effects: [.catalog(.send(.thisMac, set))]) {
            CatalogWindowSamples.asked(set, in: &$0)
            $0.workspaces[0].color = nil
        }
    }

    @Test func resettingTheIconClearsTheIconAndTheColour() {
        var state = Self.mirrored()
        let set = CatalogRequest.set(id: 2, workspace: Self.work, clear: [CatalogRequest.iconField, CatalogRequest.colorField])

        expect(.workspace(1, .iconReset), on: &state, effects: [.catalog(.send(.thisMac, set))]) {
            CatalogWindowSamples.asked(set, in: &$0)
            $0.workspaces[0].icon = nil
            $0.workspaces[0].color = nil
        }
    }

    /// A symbol from a newer Zutto shows the default icon here, and a colour picked
    /// here keeps it in the catalog.
    @Test func anUnknownSymbolSurvivesAColourChange() {
        var catalog = CatalogWindowSamples.twoWorkspaces()

        catalog.items = catalog.workspaces.map { workspace in
            var workspace = workspace

            workspace.icon = "symbol.of.a.newer.zutto"

            return .workspace(workspace)
        }

        var state = Self.mirrored(catalog)

        #expect(state.workspaces[0].icon == nil)

        let set = CatalogRequest.set(id: 2, workspace: Self.work, color: "red")

        expect(.workspace(1, .colorPicked(.red)), on: &state, effects: [.catalog(.send(.thisMac, set))]) {
            CatalogWindowSamples.asked(set, in: &$0)
            $0.workspaces[0].color = .red
        }

        #expect(state.catalog.machines[.thisMac]?.view?.workspaces[0].icon == "symbol.of.a.newer.zutto")
    }

    /// What changes nothing is not asked, so that it undoes nothing another window
    /// asked meanwhile.
    @Test func aChangeToWhatTheWorkspaceIsAlreadyIsNotAsked() {
        var state = Self.mirrored()

        expect(.workspace(1, .rename("Work")), on: &state)
        expect(.workspace(2, .colorPicked(nil)), on: &state)
        expect(.moveWorkspaces([1], before: 2), on: &state)
        expect(.moveWorkspaces([2], before: nil), on: &state)
    }

    @Test func reorderingWorkspacesAsksAMove() {
        var state = Self.mirrored()
        let move = CatalogRequest.move(id: 2, workspace: Self.play, into: nil, to: 0)
        let work = state.workspaces[0]
        let play = state.workspaces[1]

        expect(.moveWorkspaces([2], before: 1), on: &state, effects: [.catalog(.send(.thisMac, move))]) {
            CatalogWindowSamples.asked(move, in: &$0)
            $0.workspaces = [play, work]
        }
    }
}
