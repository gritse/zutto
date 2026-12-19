//
//  ShownPanesTests.swift
//  ZuttoTests
//

import CoreGraphics
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// The panes on screen as the views take them: where each is, the dividers between
/// them, which are dimmed, what each shows by its tab's phase, and the divider being
/// dragged laid over the layout.
struct ShownPanesTests {
    private static func state(_ workspace: Workspace) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [workspace]
        state.selection = workspace.id

        return state
    }

    @Test func aTabOfItsOwnFillsTheArea() {
        let panes = Self.state(.sample(tabs: [1, 2], selected: 2)).shownPanes

        #expect(panes?.panes.map(\.frame) == [CGRect(x: 0, y: 0, width: 1, height: 1)])
        #expect(panes?.panes.first?.isDimmed == false)
        #expect(panes?.dividers.isEmpty == true)
    }

    @Test func aSplitsPanesShareTheAreaAndTheUnfocusedOnesAreDimmed() {
        let panes = Self.state(.sample(tabs: [1, 2, 3], selected: 3, splits: [[1, 2, 3]])).shownPanes

        #expect(panes?.panes.map(\.id) == [tabID(1, 1), tabID(1, 2), tabID(1, 3)])
        #expect(panes?.panes.map(\.frame) == [
            CGRect(x: 0, y: 0, width: 1, height: 0.5),
            CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5),
            CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
        ])
        #expect(panes?.panes.map(\.isDimmed) == [true, true, false])
        #expect(panes?.dividers.map(\.path) == [[], [.second]])
        #expect(panes?.dividers.map(\.axis) == [.vertical, .horizontal])
    }

    @Test func eachPaneShowsWhatItsTabsPhaseSays() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1, splits: [[1, 2]])

        workspace.tabs[1].relay?.phase = .detached

        #expect(Self.state(workspace).shownPanes?.panes.map(\.content) == [.terminal, .detached])

        workspace.tabs[1].relay?.phase = .lost(.replaced)

        #expect(Self.state(workspace).shownPanes?.panes.map(\.content) == [.terminal, .taken])
    }

    @Test func theDividerBeingDraggedIsLaidOverTheLayout() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1, splits: [[1, 2]])

        workspace.splitResize = SplitResize(split: workspace.splits[0].id, path: [], ratio: 0.25)

        let panes = Self.state(workspace).shownPanes

        #expect(panes?.panes.map(\.frame.width) == [0.25, 0.75])
        #expect(panes?.dividers.first?.ratio == 0.25)
    }

    /// A pane added beside another shares its room, half each; the other panes keep
    /// theirs.
    @Test func aNewPaneSharesItsNeighboursRoom() {
        let layout = CatalogSplitNode.sample(["a", "b"]).inserting("c", beside: "b", direction: .down)

        #expect(layout == .split(
            axis: .horizontal,
            ratio: 0.5,
            first: .pane(session: "a"),
            second: .split(axis: .vertical, ratio: 0.5, first: .pane(session: "b"), second: .pane(session: "c"))
        ))
        #expect(CatalogSplitNode.pair("a", "b", direction: .left) == .split(axis: .horizontal, ratio: 0.5, first: .pane(session: "b"), second: .pane(session: "a")))
        #expect(layout.settingRatio(0.3, at: [.second]).dividers(of: "s").map(\.ratio) == [0.5, 0.3])
    }
}
