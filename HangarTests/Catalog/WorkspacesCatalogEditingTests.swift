//
//  WorkspacesCatalogEditingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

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

    /// A symbol from a newer Hangar shows the default icon here, and a colour picked
    /// here keeps it in the catalog.
    @Test func anUnknownSymbolSurvivesAColourChange() {
        var catalog = CatalogWindowSamples.twoWorkspaces()

        catalog.workspaces[0].icon = "symbol.of.a.newer.hangar"

        var state = Self.mirrored(catalog)

        #expect(state.workspaces[0].icon == nil)

        let set = CatalogRequest.set(id: 2, workspace: Self.work, color: "red")

        expect(.workspace(1, .colorPicked(.red)), on: &state, effects: [.catalog(.send(.thisMac, set))]) {
            CatalogWindowSamples.asked(set, in: &$0)
            $0.workspaces[0].color = .red
        }

        #expect(state.catalog.machines[.thisMac]?.view?.workspaces[0].icon == "symbol.of.a.newer.hangar")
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
        let move = CatalogRequest.move(id: 2, workspace: Self.play, to: 0)
        let work = state.workspaces[0]
        let play = state.workspaces[1]

        expect(.moveWorkspaces([2], before: 1), on: &state, effects: [.catalog(.send(.thisMac, move))]) {
            CatalogWindowSamples.asked(move, in: &$0)
            $0.workspaces = [play, work]
        }
    }

    /// "Log In…" makes a workspace on this Mac outside the catalog, which comes after
    /// the catalog's: one dropped before it goes after the catalog's last, and it is
    /// not moved among them.
    @Test func aWorkspaceOutsideTheCatalogStaysAfterTheCatalogs() {
        var state = Self.mirrored()

        state.createdCount = 3
        state.workspaces.append(Workspace(id: 3, number: 9, machine: nil))

        let move = CatalogRequest.move(id: 2, workspace: Self.work, to: 1)
        let work = state.workspaces[0]
        let play = state.workspaces[1]
        let outside = state.workspaces[2]
        var before = state

        expect(.moveWorkspaces([1], before: 3), on: &state, effects: [.catalog(.send(.thisMac, move))]) {
            CatalogWindowSamples.asked(move, in: &$0)
            $0.workspaces = [play, work, outside]
        }

        expect(.moveWorkspaces([1], before: nil), on: &before, effects: [.catalog(.send(.thisMac, move))]) {
            CatalogWindowSamples.asked(move, in: &$0)
            $0.workspaces = [play, work, outside]
        }

        expect(.moveWorkspaces([3], before: 1), on: &state)
    }
}
