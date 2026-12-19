//
//  PaneAreaView.swift
//  Zutto
//

import SwiftUI
import ZuttoRelay

/// The panes of the focused tab's entry, each framed from its room in the unit square,
/// and the dividers between them, in one flat stack keyed by tab: when the layout
/// changes a pane only gets another frame, and its terminal view does not leave the
/// window and come back.
struct PaneAreaView: View {
    let panes: ShownPanes

    /// The terminal of a pane, while its session runs.
    let terminal: (WorkspaceTab.ID) -> (any TabTerminal)?

    let config: Config

    /// The text in a pane's find bar, where the store keeps it.
    let searchText: (WorkspaceTab.ID) -> Binding<String>

    let send: (TabsAction) -> Void

    var body: some View {
        GeometryReader { area in
            ZStack(alignment: .topLeading) {
                ForEach(panes.panes) { pane in
                    PaneView(pane: pane, terminal: terminal(pane.id), config: config, searchText: searchText(pane.id), send: send)
                        .frame(width: pane.frame.width * area.size.width, height: pane.frame.height * area.size.height)
                        .offset(x: pane.frame.minX * area.size.width, y: pane.frame.minY * area.size.height)
                }

                ForEach(panes.dividers) { place in
                    SplitDivider(place: place, area: area.size, color: Color(nsColor: config.splitDividerColor), send: send)
                }
            }
            .frame(width: area.size.width, height: area.size.height, alignment: .topLeading)
            .coordinateSpace(.named(SplitDivider.space))
        }
    }
}

#Preview {
    let first = WorkspaceTab.ID(workspace: 1, number: 1)
    let second = WorkspaceTab.ID(workspace: 1, number: 2)

    PaneAreaView(
        panes: ShownPanes(
            panes: [
                ShownPane(id: first, frame: CGRect(x: 0, y: 0, width: 0.5, height: 1), content: .detached, isFocused: true, isDimmed: false, search: nil, imagePasteNote: nil),
                ShownPane(id: second, frame: CGRect(x: 0.5, y: 0, width: 0.5, height: 1), content: .taken, isFocused: false, isDimmed: true, search: nil, imagePasteNote: nil),
            ],
            dividers: [SplitDividerPlace(split: "", path: [], axis: .horizontal, rect: CGRect(x: 0, y: 0, width: 1, height: 1), ratio: 0.5)]
        ),
        terminal: { _ in nil },
        config: Config(),
        searchText: { _ in .constant("") },
        send: { _ in }
    )
    .frame(width: 500, height: 300)
}
