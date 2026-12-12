//
//  WorkspacesState+Clipboard.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// What `clipboardReduce` is told of the tab.
    func clipboardContext(of tab: WorkspaceTab.ID) -> ClipboardContext {
        ClipboardContext(read: config.clipboardRead, write: config.clipboardWrite, isShown: shownTab == tab)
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

        return clipboardReduce(state: &workspaces[workspace].tabs[tab].clipboard, action: action, context: context)
            .map(WorkspacesEffect.clipboard)
    }

    /// Follows every tab's clipboard after every action, whatever it was:
    ///
    /// - a tab whose session is gone (its shell ended, its session lost) has nothing
    ///   waiting and nothing allowed any more;
    /// - a tab whose view is gone, its session running on (detached, let go of), has
    ///   a read that waited refused, and a write dropped;
    /// - with other settings than before the action, what waits is decided anew;
    /// - the tab the window shows has a read that waits looked at, and a tab that is
    ///   not shown forgets what its read was shown.
    ///
    /// - Parameter before: The settings before the action.
    mutating func followClipboards(settingsBefore before: (read: ClipboardAccess, write: ClipboardAccess)) -> [WorkspacesEffect] {
        let shown = shownTab
        let settingsChanged = before.read != config.clipboardRead || before.write != config.clipboardWrite
        var effects: [ClipboardEffect] = []

        for workspace in workspaces.indices {
            for index in workspaces[workspace].tabs.indices {
                let tab = workspaces[workspace].tabs[index]
                var clipboard = tab.clipboard

                guard clipboard.isWaiting || !clipboard.allowed.isEmpty else {
                    continue
                }

                switch tab.relay?.phase {
                case .lost:
                    clipboard.sessionEnded()

                case .detached, .unattached, .rejoining:
                    effects += clipboard.viewWent(tab.id)

                case .attached, .reconnecting, nil:
                    if settingsChanged {
                        effects += clipboard.decideAgain(tab.id, by: clipboardContext(of: tab.id))
                    }

                    if tab.id == shown {
                        effects += clipboard.shown(tab.id)
                    } else {
                        clipboard.hidden()
                    }
                }

                workspaces[workspace].tabs[index].clipboard = clipboard
            }
        }

        return effects.map(WorkspacesEffect.clipboard)
    }

    /// The question the sheet shows: the one of the tab the window shows, once the
    /// clipboard was looked at for a read. One at a time, and never a hidden tab's.
    var clipboardQuestion: ClipboardQuestion? {
        shownTab.flatMap { workspaces[id: $0.workspace]?.tabs[id: $0]?.clipboard.questionToShow }
    }

    /// What the clipboard's sheet is presented from, with the shown tab's label and
    /// machine. It waits while the import's sheet is on screen, which has the window.
    var clipboardSheet: ClipboardSheetItem? {
        guard claudeImportSheet == nil, let tab = shownTab, let question = clipboardQuestion, let workspace = selectedWorkspace else {
            return nil
        }

        let label = workspace.windowTitle(.tab, numbersTabs: config.numbersTabs, workspaceTitle: config.workspaceTitle)

        return ClipboardSheetItem(tab: tab, question: question, tabLabel: label, machine: workspace.machine)
    }
}
