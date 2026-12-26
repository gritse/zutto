//
//  ZuttoStore+Changes.swift
//  ZuttoEngine
//

// A change is shown before the function returns, and asked of the machine's Zutto
// behind it. One that fails takes the list back to what the machine has, by
// itself, and `failedChanges` says so. Nothing here waits or throws, and nothing
// does nothing in silence: what is not asked, as of a machine that takes no changes
// or about a tab that is gone, is a failed change too. Only what is so already is no
// failure and tells nothing: the name a thing has, an order that stays, a tab that
// is closed.
//
// One exception, as for the machines (`ZuttoStore+Machines.swift`): called from
// inside an observation's own change, a change is made right after the function
// returned, so `newTab` and `newWorkspace` answer `nil` although they may be made.
extension ZuttoStore {
    /// The changes that failed, as one value for one notice. While it is not put away it stays as it is: a notice
    /// that is up does not show another value. What fails meanwhile waits, and is the next value once this one
    /// was put away. Setting `nil` puts this value away; setting anything else does nothing, as only the engine
    /// says what failed.
    public var failedChanges: FailedChanges? {
        get {
            failed
        }

        set {
            if newValue == nil, failed != nil {
                send(.change(.putAwayWhatFailed))
            }
        }
    }

    /// A tab at the end of a workspace. Its id can be pushed at once: the tab is in the list, `.starting`. `nil`
    /// when nothing was asked, which `failedChanges` says then: the machine takes no changes, or the workspace is
    /// gone. The shell starts in the directory, a path on that machine, or in the home folder: pass a tab's
    /// `directory` to start beside it.
    @discardableResult
    public func newTab(in workspace: Workspace.ID, startingIn directory: String? = nil) -> WorkspaceTab.ID? {
        let tab = WorkspaceTab.ID(machine: workspace.machine, session: newListID())

        send(.change(.newTab(tab, in: workspace, directory: directory)))

        return showing.listedTabs[tab] == nil ? nil : tab
    }

    /// A workspace with a first tab, at the end of a folder or of the top level. **It returns the tab's id**, which
    /// is what a screen opens; the tab knows its workspace. `nil` when nothing was asked, which `failedChanges`
    /// says then.
    @discardableResult
    public func newWorkspace(on machine: Machine.ID, in folder: WorkspaceFolder.ID? = nil, startingIn directory: String? = nil) -> WorkspaceTab.ID? {
        let workspace = Workspace.ID(machine: machine, workspace: newListID())
        let tab = WorkspaceTab.ID(machine: machine, session: newListID())

        send(.change(.newWorkspace(workspace, tab: tab, in: folder, directory: directory)))

        return showing.listedTabs[tab] == nil ? nil : tab
    }

    /// Names a tab. A name that is empty, or of blanks alone, gives the automatic one back; a long one is cut.
    public func rename(_ tab: WorkspaceTab.ID, to name: String) {
        send(.change(.renameTab(tab, to: name)))
    }

    /// Names a workspace. A name that is empty, or of blanks alone, gives the automatic one back; a long one is cut.
    public func rename(_ workspace: Workspace.ID, to name: String) {
        send(.change(.renameWorkspace(workspace, to: name)))
    }

    /// Moves tabs to a place of a workspace: before another tab of it, or to its end with `nil`, which is what
    /// `reorderContainer` of iOS 27 reports. They may come from other workspaces of the same machine, and keep the
    /// order the list has them in. A pane takes its whole split along; a place before a later pane of a split is
    /// the place before that split, and a place before a tab that moves itself is before the next one that stays.
    /// Nothing moves to another machine: such a tab stays where it is, and is a failed change.
    public func move(_ tabs: [WorkspaceTab.ID], before other: WorkspaceTab.ID?, in workspace: Workspace.ID) {
        send(.change(.moveTabs(tabs, before: other, in: workspace)))
    }

    /// Moves workspaces and folders to a place of a machine's list: into a folder, or to the top level with `nil`,
    /// before another item there, or to the end with `nil`. They keep the order the list has them in. The machine
    /// is the folder's, else the other item's, else the first moved item's; an item of another machine stays
    /// where it is, and is a failed change.
    public func move(_ items: [ListItem.ID], before other: ListItem.ID?, in folder: WorkspaceFolder.ID?) {
        send(.change(.moveItems(items, before: other, in: folder)))
    }

    /// What closing a tab would end, to ask the person. With its workspace when the tab is the last one there, as
    /// the workspace goes with it. `nil` when the tab is gone already.
    public func closingQuestion(for tab: WorkspaceTab.ID) -> ClosingQuestion? {
        state.closingQuestion(for: tab)
    }

    /// What closing a workspace would end, to ask the person: each of its tabs, and the workspace. `nil` when the
    /// workspace is gone already.
    public func closingQuestion(for workspace: Workspace.ID) -> ClosingQuestion? {
        state.closingQuestion(for: workspace)
    }

    /// Closes exactly the tabs the question lists, whatever runs in them by now, and then the workspace it names
    /// if it is empty by then. A tab that came since is not closed, nor the workspace it is in. What is gone
    /// already is closed, and no failure.
    public func close(_ question: ClosingQuestion) {
        send(.change(.close(question)))
    }

    /// Starts a tab's ended session again, in the directory it was in, as its terminal's `startAgain()` does: the
    /// tab is `.starting` at once. A start the machine refuses is a failed change, and the tab is `.ended` again.
    /// A tab that runs, or is being started, is left as it is.
    public func startAgain(_ tab: WorkspaceTab.ID) {
        send(.tab(.startAgain(tab)))
    }
}
