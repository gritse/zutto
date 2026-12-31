//
//  TabAction.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// Everything that can change the open tab, but for what the machines, their agents
/// and the app's leaving mean for it, which `mobileReduce` tells the tab's part
/// itself.
nonisolated enum TabAction: Equatable, Sendable {
    // MARK: The surfaces

    /// A surface that shows this tab came into sight.
    case surfaceAppeared(Int, WorkspaceTab.ID, isHidden: Bool = false)

    /// A surface went out of sight.
    case surfaceDisappeared(Int)

    /// A surface in sight is hidden by its own screen from now on, or no more.
    case surfaceHid(Int, Bool)

    /// A surface was handed another tab's terminal.
    case surfaceShows(Int, WorkspaceTab.ID)

    /// A turn after the last surface went out of sight: the tab is put away unless
    /// another surface came into sight meanwhile, as when one is pushed over another.
    case putAwayDue

    // MARK: The person

    /// Attach again now.
    case tryAgain(WorkspaceTab.ID)

    /// Take the tab from the other Zutto that shows it.
    case showHere(WorkspaceTab.ID)

    /// Start the tab's ended session again.
    case startAgain(WorkspaceTab.ID)

    /// What was in doubt was dealt with.
    case doubtDealtWith(WorkspaceTab.ID)

    // MARK: The session

    /// The session painted the view of this attach.
    case painted(attach: Int)

    /// The connection of this attach ended without the tab letting go of it, and
    /// what was typed into it that its session printed nothing after.
    case lost(attach: Int, SessionLoss, unconfirmed: DoubtfulInput?)

    /// The shell of this attach's session ended by itself, as after `exit`. The
    /// session lives on while a window shows it, so the tab lets go: its agent then
    /// closes it, or says how it ended.
    case shellEnded(attach: Int)

    /// An attach was let go of with something typed that is not settled, and its
    /// machine is asked how its program ended.
    case endAsked(attach: Int)

    /// The machine answered, or did not in time: what was typed into the attach is
    /// in doubt, unless the machine said that its program read everything.
    case endAnswered(attach: Int, WorkspaceTab.ID, inDoubt: DoubtfulInput?)

    /// The wait before the tab attaches again is over.
    case attachDue(WorkspaceTab.ID)

    /// This attach has taken long.
    case slow(attach: Int)
}
