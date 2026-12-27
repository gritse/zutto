//
//  OpenTab.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// The open tab: where it is with its session, by the shared rules
/// (`SessionAttachment`), and what is the phone's own on top.
nonisolated struct OpenTab: Equatable, Sendable {
    let id: WorkspaceTab.ID

    /// Where the tab is with its session, and how often it tried again.
    var attachment = SessionAttachment(phase: .unattached)

    /// The number of the attach whose client the tab has, or `nil` while it has
    /// none. No attach is made beside one that is there: the session would take the
    /// second client for another window's.
    var attach: Int?

    /// The attach under which the tab's machine said that the session ended: while
    /// it is the tab's, the tab's connection is the ended session's, and has not
    /// noticed yet.
    var endedUnder: Int?

    /// Whether the tab still has the connection of a session that its machine said
    /// ended.
    var hasAnEndedSessionsAttach: Bool {
        attach != nil && attach == endedUnder
    }

    /// Whether a view of the tab was painted and is still on screen, under whatever
    /// covers it.
    var hasPicture = false

    /// Whether the last attach was made on the person's word, taking the session from
    /// whatever window shows it.
    var takesBack = false

    /// Whether the attach under way has taken long.
    var isSlow = false

    init(_ id: WorkspaceTab.ID) {
        self.id = id
    }
}
