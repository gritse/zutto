//
//  PreviewScene.swift
//  ZuttoEngine
//

/// A ready-made store for a preview, named for what it shows: `ZuttoStore.preview(.loginRefused)`. Every name of a
/// person, a host and a folder in them is made up.
public nonisolated enum PreviewScene: String, CaseIterable, Sendable {
    /// An ordinary day: three machines, one connected with folders, workspaces and tabs of every signal, a Mac that
    /// is being connected to, and one that is not reached and still shows what it had.
    case everyday

    /// No machine yet, and this phone's key to copy.
    case firstLaunch

    /// One machine that is being connected to, and stays so.
    case connecting

    /// One machine that shows a host key nobody trusted yet: `Machine.hostKeyQuestion`.
    case hostKeyUnknown

    /// One machine that shows another key than the trusted one: `Machine.changedHostKey`.
    case hostKeyChanged

    /// One machine that does not take this phone's key.
    case loginRefused

    /// One machine that does not answer; it shows the list it had. It says that it is tried again by itself, and
    /// stands still all the same: a played machine answers again only when the person tries, so that a preview
    /// that is only looked at does no work.
    case notReached

    /// One machine whose Zutto is older than this app needs.
    case olderZutto

    /// One machine for each kind of trouble, called after it, and one whose Zutto hands over to a newer one.
    case troubles

    /// Ten machines of thirty tabs.
    case crowded

    /// Names as long as an agent keeps them, emoji, and Arabic and Hebrew, which are written from right to left.
    case longNames

    /// Tabs that need the person on two machines, among others that work, finished and failed: for an inbox.
    case needsYou

    /// The everyday list with two changes that failed, to be put away.
    case failedChange

    /// The everyday list, on machines that refuse every change.
    case refusing

    /// The list of machines cannot be read: nothing is shown until the person starts over.
    case unreadableList

    /// The everyday list, which could not be written down on this phone.
    case notSaved

    /// This phone's key cannot be used, with a machine that waits for one.
    case keyUnusable

    /// One connected machine on which nothing reports.
    case quiet

    /// One connected machine on which nothing is open.
    case noWorkspaces

    /// Four machines that stand each otherwise with telling this phone what happens there, once the person turns
    /// notifications on: `ZuttoStore.notifications`. One tells, one is not connected, one has an older Zutto, and one does
    /// not reach the push server.
    case notifications

    /// The same machines, on a phone whose person lets the app show no notifications.
    case notificationsDenied

    /// Two machines, and a notification about a tab of the first that the person has just tapped.
    case notificationTapped

    /// The everyday list, with a message that was left unsent in the tab that has ended, "zsh" of "Old site".
    case messageInEndedTab
}
