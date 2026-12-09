//
//  WorkspaceView.swift
//  Hangar
//

import SwiftUI

/// The content of one workspace: its tab strip, the find bar of the selected tab while a
/// search is open in it, and that tab's terminal below, or a note in its place while
/// the tab is detached, or while a workspace on another machine has no terminal to show.
struct WorkspaceView: View {
    let workspace: Workspace

    /// What is said in place of the terminal while a workspace on another machine
    /// has none to show: its tab is connecting, or its machine is not in the list.
    var note: WorkspaceNote?

    /// The selected tab, when it is a catalog's whose session ended: why, with a
    /// button that starts it again, in place of its terminal.
    var ended: EndedTab?

    /// The terminal of the selected tab, while its session is running.
    let terminal: (any TabTerminal)?

    /// What is said over the terminal about the images pasted into the selected tab.
    var imagePasteNote: ImagePasteNote?

    let config: Config

    /// The workspace's tabs as the tab strip shows them. Without any, and while the
    /// settings hide the strip, there is none: the terminal starts right below the
    /// title bar.
    var tabStrip: [TabStripEntry]?

    /// The text in the find bar of the selected tab, where the store keeps it.
    @Binding var searchText: String

    let send: (TabsAction) -> Void

    /// Has the selected tab tried again, when the note offers it.
    private func reconnectSelectedTab(offered: Bool) -> (() -> Void)? {
        guard offered, let tab = workspace.selectedTab else {
            return nil
        }

        return {
            send(.tab(tab, .reconnect))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let tabStrip {
                TabStrip(entries: tabStrip, selection: workspace.selectedTab, send: send)
            }

            if let tab = workspace.selectedTab, let search = workspace.selectedSearch {
                FindBar(
                    text: $searchText,
                    summary: search.matches?.summary,
                    canNavigate: search.canNavigate,
                    focusRequests: search.focusRequests,
                    navigate: { send(.search(.navigate($0), in: tab)) },
                    end: { send(.search(.end, in: tab)) }
                )
                // A bar of its own for each tab, so that one tab's text is not typed into another's.
                .id(tab)
            }

            if let note, note.isOverTheTerminal {
                ReconnectingTabView(note: note, terminal: terminal, config: config, reconnect: reconnectSelectedTab(offered: note.offersReconnect))
            } else if let note {
                WorkspaceNoteView(note: note, config: config)
            } else if workspace.tabs.isEmpty {
                ContentUnavailableView {
                    Label("No Tabs", systemImage: "rectangle.dashed")
                } actions: {
                    Button("New Tab") {
                        send(.newTab)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if workspace.isSelectedTabDetached {
                DetachedTabView(config: config)
            } else if let ended {
                EndedTabView(ended: ended, config: config) {
                    send(.tab(ended.tab, .startAgain))
                }
            } else if let taken = workspace.selectedTabTakenByAnotherHangar {
                TakenTabView(config: config) {
                    send(.tab(taken, .reconnect))
                }
            } else {
                ShellView(terminal: terminal, config: config)
                    .overlay(alignment: .bottom) {
                        if let imagePasteNote {
                            ImagePasteNoteView(note: imagePasteNote)
                        }
                    }
            }
        }
        // Up into the room of the title bar, which shows it when it is see-through. It takes
        // no clicks: SwiftUI tells AppKit that a press on a background that does must not
        // move the window, and the title above it could then not be dragged.
        .background {
            Color(nsColor: config.workspaceBackground)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
        .navigationTitle(
            workspace.windowTitle(
                config.windowTitle,
                numbersTabs: config.numbersTabs,
                workspaceTitle: config.workspaceTitle
            )
        )
    }
}

#Preview("With tabs") {
    let workspace = Workspace.sample(tabs: [1, 2], selected: 2)

    WorkspaceView(
        workspace: workspace,
        terminal: nil,
        config: Config(),
        tabStrip: workspace.tabStripEntries(),
        searchText: .constant(""),
        send: { _ in }
    )
    .frame(width: 500, height: 300)
}

#Preview("Without the tab strip") {
    WorkspaceView(
        workspace: .sample(tabs: [1], selected: 1),
        terminal: nil,
        config: Config(),
        searchText: .constant(""),
        send: { _ in }
    )
    .frame(width: 500, height: 300)
}

#Preview("Detached tab") {
    var workspace = Workspace.sample(tabs: [1, 2], selected: 2)

    workspace.tabs[1].relay = TabRelay(phase: .detached)

    return WorkspaceView(
        workspace: workspace,
        terminal: nil,
        config: Config(),
        tabStrip: workspace.tabStripEntries(),
        searchText: .constant(""),
        send: { _ in }
    )
    .frame(width: 500, height: 300)
}

#Preview("Connecting to a machine") {
    var workspace = Workspace.sample(tabs: [1, 2], selected: 2, machine: "Playground")

    workspace.tabs[1].relay = TabRelay(phase: .rejoining)

    return WorkspaceView(
        workspace: workspace,
        note: .connecting(machine: "Playground"),
        terminal: nil,
        config: Config(),
        tabStrip: workspace.tabStripEntries(),
        searchText: .constant(""),
        send: { _ in }
    )
    .frame(width: 500, height: 300)
}

#Preview("Empty") {
    WorkspaceView(workspace: .sample(), terminal: nil, config: Config(), tabStrip: [], searchText: .constant(""), send: { _ in })
        .frame(width: 500, height: 300)
}
