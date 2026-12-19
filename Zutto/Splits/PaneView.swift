//
//  PaneView.swift
//  Zutto
//

import SwiftUI

/// One pane of the pane area: its find bar while a search is open in it, and its
/// terminal or the note in its place, dimmed while another pane of the tab has the
/// focus. A pane that shows no terminal takes a click as the focus; a terminal reports
/// a click itself.
struct PaneView: View {
    let pane: ShownPane

    /// The pane's terminal, while its session runs.
    let terminal: (any TabTerminal)?

    let config: Config

    /// The text in the pane's find bar, where the store keeps it.
    @Binding var searchText: String

    let send: (TabsAction) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let search = pane.search {
                FindBar(
                    text: $searchText,
                    summary: search.matches?.summary,
                    canNavigate: search.canNavigate,
                    focusRequests: search.focusRequests,
                    navigate: { send(.search(.navigate($0), in: pane.id)) },
                    end: { send(.search(.end, in: pane.id)) }
                )
            }

            content
        }
        .overlay {
            if pane.isDimmed {
                Rectangle()
                    .fill(Color(nsColor: config.unfocusedSplitFill))
                    .opacity(1 - config.unfocusedSplitOpacity)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch pane.content {
        case .terminal:
            ShellView(terminal: terminal, config: config)
                .overlay(alignment: .bottom) {
                    if let note = pane.imagePasteNote {
                        ImagePasteNoteView(note: note)
                    }
                }

        case .reconnecting(let note):
            ReconnectingTabView(note: note, terminal: terminal, config: config, reconnect: note.offersReconnect ? { send(.tab(pane.id, .reconnect)) } : nil)
                .contentShape(.rect)
                .onTapGesture { send(.terminal(pane.id, .focused)) }

        case .note(let note):
            WorkspaceNoteView(note: note, config: config)
                .contentShape(.rect)
                .onTapGesture { send(.terminal(pane.id, .focused)) }

        case .detached:
            DetachedTabView(config: config)
                .contentShape(.rect)
                .onTapGesture { send(.terminal(pane.id, .focused)) }

        case .ended(let ended):
            EndedTabView(ended: ended, config: config) {
                send(.tab(ended.tab, .startAgain))
            }
            .contentShape(.rect)
            .onTapGesture { send(.terminal(pane.id, .focused)) }

        case .taken:
            TakenTabView(config: config) {
                send(.tab(pane.id, .reconnect))
            }
            .contentShape(.rect)
            .onTapGesture { send(.terminal(pane.id, .focused)) }
        }
    }
}

#Preview {
    PaneView(
        pane: ShownPane(id: WorkspaceTab.ID(workspace: 1, number: 1), frame: .zero, content: .detached, isFocused: false, isDimmed: true, search: nil, imagePasteNote: nil),
        terminal: nil,
        config: Config(),
        searchText: .constant(""),
        send: { _ in }
    )
    .frame(width: 400, height: 300)
}
