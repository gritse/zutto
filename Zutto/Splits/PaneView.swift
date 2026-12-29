//
//  PaneView.swift
//  Zutto
//

import SwiftUI

/// One pane of the pane area: its find bar while a search is open in it, and its
/// terminal or the note in its place, dimmed while another pane of the tab has the
/// focus, with its context menu. A pane that shows no terminal takes a click as the
/// focus; a terminal reports a click itself. It says when the pointer moves over it,
/// which the window may take as the focus (`focus-follows-mouse`).
struct PaneView: View {
    let pane: ShownPane

    /// The pane's terminal, while its session runs.
    let terminal: (any TabTerminal)?

    let config: Config

    /// The text in the pane's find bar, where the store keeps it.
    @Binding var searchText: String

    /// Takes what the person does to the pane, and to its find bar.
    let send: (TabAction) -> Void
    let searchSend: (SearchAction) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let search = pane.search {
                FindBar(
                    text: $searchText,
                    summary: search.matches?.summary,
                    canNavigate: search.canNavigate,
                    focusRequests: search.focusRequests,
                    navigate: { searchSend(.navigate($0)) },
                    end: { searchSend(.end) },
                    tookKeyboard: { searchSend(.tookKeyboard) }
                )
            }

            content
        }
        .modifier(PointerMoveWatch(frame: pane.frame, isOn: pane.followsPointer) {
            send(.pointerMoved)
        })
        .contextMenu {
            PaneContextMenu(
                menu: pane.menu,
                clickedPicture: terminal?.clickedPicture,
                copyPicture: { NSPasteboard.general.setPicture($0) },
                send: send
            )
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
            ReconnectingTabView(note: note, terminal: terminal, config: config, reconnect: note.offersReconnect ? { send(.reconnect) } : nil)
                .contentShape(.rect)
                .onTapGesture { send(.focusRequested) }

        case .note(let note):
            WorkspaceNoteView(note: note, config: config)
                .contentShape(.rect)
                .onTapGesture { send(.focusRequested) }

        case .detached:
            DetachedTabView(config: config)
                .contentShape(.rect)
                .onTapGesture { send(.focusRequested) }

        case .ended(let ended):
            EndedTabView(ended: ended, config: config) {
                send(.startAgain)
            }
            .contentShape(.rect)
            .onTapGesture { send(.focusRequested) }

        case .taken:
            TakenTabView(config: config) {
                send(.reconnect)
            }
            .contentShape(.rect)
            .onTapGesture { send(.focusRequested) }
        }
    }
}

#Preview {
    PaneView(
        pane: ShownPane(id: WorkspaceTab.ID(workspace: 1, number: 1), frame: .zero, content: .detached, isDimmed: true, search: nil, imagePasteNote: nil),
        terminal: nil,
        config: Config(),
        searchText: .constant(""),
        send: { _ in },
        searchSend: { _ in }
    )
    .frame(width: 400, height: 300)
}
