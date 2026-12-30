//
//  PushTaps.swift
//  ZuttoEngine
//

/// The notifications the person taps, and the tab they look at.
nonisolated struct PushTaps: Equatable, Sendable {
    /// The notification that was tapped, until it is known what it leads to, and the one that
    /// was tapped last.
    var tap: PushTap?
    var last: PushTap?

    /// What it leads to, until a screen shows it.
    var target: NotificationTarget?

    /// The tab it leads to, while its machine's list is from before and has no such tab: it may
    /// have been opened since, so that list does not say that it is gone.
    var expected: WorkspaceTab.ID?

    /// The tab it led to, while its machine is not connected and the person has not left it:
    /// the same computer may be connected under another name in a moment.
    var waiting: WorkspaceTab.ID?

    /// Whether the tab that waits was open since.
    var wasOpened = false

    /// The tab the person looks at, whose notification was taken away.
    var watched: WorkspaceTab.ID?

    /// Whether a sheet is over the app's screens, so that nobody looks at a tab.
    var isUnderASheet = false
}
