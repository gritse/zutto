//
//  WorkspacesState+Clipboard.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// What `clipboardReduce` is told of the tab.
    func clipboardContext(of tab: WorkspaceTab.ID) -> ClipboardContext {
        ClipboardContext(read: config.clipboardRead, write: config.clipboardWrite, isShown: shownTabs.contains(tab))
    }

    /// What a program in a tab asked of the clipboard, or what was answered about it,
    /// on its tab. A tab that is gone has nobody to answer.
    mutating func reduceClipboard(_ action: ClipboardAction) -> [WorkspacesEffect] {
        let id = action.tab
        let context = clipboardContext(of: id)

        guard let workspace = workspaces.firstIndex(where: { $0.id == id.workspace }),
              let tab = workspaces[workspace].tabs.firstIndex(where: { $0.id == id }) else {
            return []
        }

        // The sheet gives the keyboard back to the focused pane, which need not be
        // the one whose program asked, nor on screen any more.
        let effects = clipboardReduce(state: &workspaces[workspace].tabs[tab].clipboard, action: action, context: context).map { effect in
            if case .focus = effect, let focused = focusedTab {
                return ClipboardEffect.focus(focused)
            }

            return effect
        }

        // The session the question or the allowance is of: another one is a new shell.
        if workspaces[workspace].tabs[tab].clipboard.hasAnything {
            workspaces[workspace].tabs[tab].clipboard.session = workspaces[workspace].tabs[tab].relay?.session
        }

        return effects.map(WorkspacesEffect.clipboard)
    }

    /// The reads that wait in each tab, for `followClipboards`.
    var waitingClipboardReads: [WorkspaceTab.ID: ClipboardReader] {
        var reads: [WorkspaceTab.ID: ClipboardReader] = [:]

        for tab in allTabs {
            reads[tab.id] = tab.clipboard.waiting[.read]?.reader(in: tab.id)
        }

        return reads
    }

    /// Follows every tab's clipboard after every action, whatever it was:
    ///
    /// - a read that waited in a tab that left the window, unless it moved, is refused,
    ///   and so is every read that waits when the app quits;
    /// - a tab whose session is gone or let go of (lost, not attached, finding it
    ///   again), or that runs another session than before, has what waited refused or
    ///   dropped, and nothing allowed any more: its next shell asks again;
    /// - a detached tab has what waited refused or dropped, and keeps what was allowed;
    /// - with other settings than before the action, what waits is decided anew;
    /// - the tab the window shows has a read that waits looked at, and a tab that is
    ///   not shown forgets what its read was shown.
    ///
    /// - Parameters:
    ///   - before: The settings before the action.
    ///   - readsBefore: The reads that waited before the action.
    ///   - moved: The tabs that moved during the action, by their ids before it.
    mutating func followClipboards(
        settingsBefore before: (read: ClipboardAccess, write: ClipboardAccess),
        readsBefore: [WorkspaceTab.ID: ClipboardReader],
        moved: Set<WorkspaceTab.ID>
    ) -> [WorkspacesEffect] {
        let shown = Set(shownTabs)
        let settingsChanged = before.read != config.clipboardRead || before.write != config.clipboardWrite
        let isQuitting = layoutPhase == .closing || layoutPhase == .closed
        let tabs = Set(allTabs.map(\.id))
        var effects: [ClipboardEffect] = []

        for (tab, reader) in readsBefore where !tabs.contains(tab) && !moved.contains(tab) {
            effects.append(.refuse(reader))
        }

        for workspace in workspaces.indices {
            for index in workspaces[workspace].tabs.indices {
                let tab = workspaces[workspace].tabs[index]
                var clipboard = tab.clipboard

                guard clipboard.hasAnything else {
                    continue
                }

                if tab.relay?.session != clipboard.session {
                    effects += clipboard.shellEnded(tab.id)
                }

                switch tab.relay?.phase {
                case _ where isQuitting:
                    effects += clipboard.dropQuestions(tab.id)

                case .lost, .unattached, .rejoining:
                    effects += clipboard.shellEnded(tab.id)

                case .detached:
                    effects += clipboard.dropQuestions(tab.id)

                case .attached, .reconnecting, nil:
                    if settingsChanged {
                        effects += clipboard.decideAgain(tab.id, by: clipboardContext(of: tab.id))
                    }

                    if shown.contains(tab.id) {
                        effects += clipboard.shown(tab.id)
                    } else {
                        clipboard.hidden()
                    }
                }

                if !clipboard.hasAnything {
                    clipboard.session = nil
                }

                workspaces[workspace].tabs[index].clipboard = clipboard
            }
        }

        return effects.map(WorkspacesEffect.clipboard)
    }

    /// The question the sheet shows, with its tab: of the panes the window shows, the
    /// focused one's first, then the others' in the layout's order, once the clipboard
    /// was looked at for a read, while the tab takes replies. One at a time, and never
    /// a hidden tab's, nor one of a tab that waits for its Mac.
    var clipboardQuestionShown: (tab: WorkspaceTab.ID, question: ClipboardQuestion)? {
        guard let workspace = selectedWorkspace else {
            return nil
        }

        for id in shownTabsFocusedFirst {
            guard let tab = workspace.tabs[id: id], tab.relay == nil || tab.relay?.phase == .attached else {
                continue
            }

            if let question = tab.clipboard.questionToShow {
                return (id, question)
            }
        }

        return nil
    }

    /// The question the sheet shows (`clipboardQuestionShown`).
    var clipboardQuestion: ClipboardQuestion? {
        clipboardQuestionShown?.question
    }

    /// What the clipboard's sheet is presented from, with its tab's label and machine.
    /// It waits while the import's sheet or the panel for a directory is on screen, which
    /// has the window.
    var clipboardSheet: ClipboardSheetItem? {
        guard claudeImportSheet == nil, !recentDirectories.isChoosing, let shown = clipboardQuestionShown, let workspace = selectedWorkspace else {
            return nil
        }

        let label = workspace.label(of: shown.tab, isNumbered: config.numbersTabs)

        return ClipboardSheetItem(tab: shown.tab, question: shown.question, tabLabel: label, machine: workspace.machine)
    }
}
