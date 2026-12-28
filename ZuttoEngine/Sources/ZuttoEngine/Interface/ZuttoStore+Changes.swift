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

    /// Holds the machines' lists as they are from now on, or lets them go, for a screen whose rows are dragged.
    /// Held, `items`, `workspaces`, a workspace's `tabs` and a folder's `items` keep what they have, in the places
    /// it has, so that nothing comes, goes or moves under a row that is dragged. A system `List` in which a row
    /// moved while another of its rows was dragged ended the app when that was tried on iOS 27.3; on iOS 27.2 it
    /// loses the drag, and the row is not moved.
    ///
    /// Say it at every update of a drag (`onDragSessionUpdated`), not only when the drag begins, and let go when
    /// the drag has ended, dropped or not: a drop is reported before that. This leaves the time between the lift
    /// and the finger's first movement: a drag's session begins only with that movement, and nothing of SwiftUI
    /// says that a row was lifted before. A list that changes in that time can send the drop to a wrong place, as
    /// a tab that comes above the lifted one does; the engine's test app says how far that goes and what was
    /// tried against it (`holdingLists(of:)` there).
    ///
    /// The engine lets go by itself too: at a change of the person's own, which is shown at once, also during a
    /// drag, where the next update holds again; when the app is left; and when it becomes active again, as after
    /// the system took a drag away. So a screen that forgets to let go holds nothing for long, and there is
    /// nothing to read here: what was held a moment ago need not be now.
    ///
    /// Everything else goes on: names, signals and counts are written as ever, a thing that went says what it
    /// said last and is still looked up, one that came is nowhere yet, a tab says the workspace it was in, and
    /// every change is asked and settled as without it. A tab that came under the hold is in the `counts`
    /// already, and in `tabsWithNews` only once it is listed.
    public func holdLists(_ holds: Bool) {
        if holds != state.holdsLists {
            send(.holdLists(holds))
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

        return state.isAsked(for: tab) ? tab : nil
    }

    /// A workspace with a first tab, at the end of a folder or of the top level. **It returns the tab's id**, which
    /// is what a screen opens; the tab knows its workspace. `nil` when nothing was asked, which `failedChanges`
    /// says then.
    @discardableResult
    public func newWorkspace(on machine: Machine.ID, in folder: WorkspaceFolder.ID? = nil, startingIn directory: String? = nil) -> WorkspaceTab.ID? {
        let workspace = Workspace.ID(machine: machine, workspace: newListID())
        let tab = WorkspaceTab.ID(machine: machine, session: newListID())

        send(.change(.newWorkspace(workspace, tab: tab, in: folder, directory: directory)))

        return state.isAsked(for: tab) ? tab : nil
    }

    /// Makes a folder at the end of a machine's list, with nothing in it. A name that is empty, or of blanks alone,
    /// makes none; a long one is cut. Its id can be moved to at once. `nil` when nothing was asked, which
    /// `failedChanges` says then, but for a name that makes none.
    @discardableResult
    public func newFolder(on machine: Machine.ID, named name: String) -> WorkspaceFolder.ID? {
        let folder = WorkspaceFolder.ID(machine: machine, folder: newListID())

        send(.change(.newFolder(folder, named: name)))

        return state.list(of: machine)?.folders[folder] == nil ? nil : folder
    }

    /// Names a tab. A name that is empty, or of blanks alone, gives the automatic one back; a long one is cut.
    public func rename(_ tab: WorkspaceTab.ID, to name: String) {
        send(.change(.renameTab(tab, to: name)))
    }

    /// Names a workspace. A name that is empty, or of blanks alone, gives the automatic one back; a long one is cut.
    public func rename(_ workspace: Workspace.ID, to name: String) {
        send(.change(.renameWorkspace(workspace, to: name)))
    }

    /// Gives a workspace an icon, one of `Workspace.icons`; `nil` gives the one back that it has by itself.
    public func setIcon(_ icon: String?, of workspace: Workspace.ID) {
        send(.change(.setIcon(workspace, to: icon)))
    }

    /// Gives a workspace's icon a colour; `nil` gives the one back that it has by itself.
    public func setColor(_ color: WorkspaceColor?, of workspace: Workspace.ID) {
        send(.change(.setColor(workspace, to: color)))
    }

    /// Names a folder. A name that is empty, or of blanks alone, changes nothing: a folder has no automatic one. A long
    /// one is cut.
    public func rename(_ folder: WorkspaceFolder.ID, to name: String) {
        send(.change(.renameFolder(folder, to: name)))
    }

    /// Deletes a folder. Nothing ends by it: what is in it takes its place in the list, in the order it had.
    public func delete(_ folder: WorkspaceFolder.ID) {
        send(.change(.deleteFolder(folder)))
    }

    /// Moves tabs to a place of a workspace: before another tab of it, or to its end with `nil`, which is what
    /// `reorderContainer` of iOS 27 reports. They may come from other workspaces of the same machine, and keep the
    /// order the list has them in. A pane takes its whole split along; a place before a later pane of a split is
    /// the place before that split, and a place before a tab that moves itself is before the next one that stays.
    /// One call is one change: when it names a tab of another machine, or one that is gone, nothing moves, and it
    /// is one failed change. A workspace that the move leaves without a tab is closed, if it is empty then, and
    /// goes from the list at once: its page may be on the path of a screen that shows the move.
    ///
    /// The end is the end the person sees: while the lists are held, behind every tab that is shown there, wherever
    /// another Zutto moved it, and before what came behind them meanwhile.
    public func move(_ tabs: [WorkspaceTab.ID], before other: WorkspaceTab.ID?, in workspace: Workspace.ID) {
        let end = other == nil && state.holdsLists
            ? showing.endShown(of: workspace, without: tabs, in: state)
            : nil

        send(.change(.moveTabs(tabs, before: other ?? end, in: workspace)))
    }

    /// Moves workspaces and folders to a place of a machine's list, its top level or a folder of it: before
    /// another item there, or to the end with `nil`. They keep the order the list has them in. The place names its
    /// machine, so it serves as the id of the list that is reordered (`reorderable(collectionID:)`). Nothing moves
    /// to another machine, and no folder into itself or into a folder inside it: such a move is a failed change.
    /// The end is the end the person sees, as for tabs.
    public func move(_ items: [ListItem.ID], before other: ListItem.ID?, in place: ListPlace) {
        let end = other == nil && state.holdsLists
            ? showing.endShown(of: place, without: items, in: state)
            : nil

        send(.change(.moveItems(items, before: other ?? end, in: place)))
    }

    /// What closing a tab would end, to ask the person. With its workspace when the tab is the last one there, as
    /// the workspace goes with it. `nil` when the tab is gone already. Ask it at the tap, not in a row's `body`: it
    /// is made anew from the machine's whole list each time, and tells nobody when what it says changes.
    public func closingQuestion(for tab: WorkspaceTab.ID) -> ClosingQuestion? {
        withMessages(state.closingQuestion(for: tab))
    }

    /// What closing a workspace would end, to ask the person: each of its tabs, and the workspace. `nil` when the
    /// workspace is gone already. Ask it at the tap, as a tab's.
    public func closingQuestion(for workspace: Workspace.ID) -> ClosingQuestion? {
        withMessages(state.closingQuestion(for: workspace))
    }

    private func withMessages(_ question: ClosingQuestion?) -> ClosingQuestion? {
        guard var question else {
            return nil
        }

        for index in question.tabs.indices {
            question.tabs[index].hasUnsentMessage = messages.isUnsent(in: question.tabs[index].id)
        }

        return question
    }

    /// Closes the tabs the question lists, whatever runs in them by now, and then the workspace it names if it
    /// is empty by then. What changed since the question is not done: a tab that came since is not closed, nor
    /// the workspace it is in. A question that names a workspace, which a workspace's does and a last tab's,
    /// closes only the tabs that are still in that workspace: one that was moved to another workspace since runs
    /// on there, and the workspace it left goes, if it is empty. A question that names none closes its tab
    /// wherever it is. What is gone already is closed, and no failure.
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
