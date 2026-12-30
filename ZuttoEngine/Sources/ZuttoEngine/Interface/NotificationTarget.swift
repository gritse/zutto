//
//  NotificationTarget.swift
//  ZuttoEngine
//

/// What a notification that the person tapped leads to.
///
/// It only shows something: whoever passes messages on can write what is around the sealed one, so nothing is asked of a
/// machine for a tap.
public nonisolated enum NotificationTarget: Equatable, Sendable {
    /// It is not known yet, as this phone did not hand out the keys or the list of machines: show nothing else that the
    /// person would take for it.
    case awaited

    /// Show this tab. It may be in no list yet, and its terminal says that its machine is being reached.
    case tab(WorkspaceTab.ID)

    /// The tab is no longer on its machine: say so.
    case closedTab

    /// Show the screen about notifications: it was the message to see that one arrives.
    case notifications

    /// Show the list: the machine is no longer there, or the message says nothing of a tab.
    case list
}
