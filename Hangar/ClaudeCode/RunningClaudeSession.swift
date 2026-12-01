//
//  RunningClaudeSession.swift
//  Hangar
//

import Foundation

/// A Claude Code session that runs somewhere on the Mac, in any terminal, as Claude Code
/// lists it.
nonisolated struct RunningClaudeSession: Identifiable, Equatable, Sendable {
    /// The id Claude Code lists the session under.
    let id: String

    /// The process that runs it.
    var pid: Int32

    /// The folder it was started in, where it is resumed.
    var folder: String

    /// The name Claude Code gave the session. Nil when it has none yet.
    var name: String?

    /// Whether Claude is at work in it right now. A session that is not is idle.
    var isBusy: Bool

    /// When it was started.
    var startedAt: Date

    /// Whether the session holds a conversation to resume. One that never got a prompt
    /// does not, and Claude Code is started anew in its place.
    var hasConversation = true

    /// What the session is called in a list: its name, or else the last part of its folder.
    var title: String {
        name ?? (folder as NSString).lastPathComponent
    }

    /// Its folder with the home folder written as `~`.
    var folderLabel: String {
        (folder as NSString).abbreviatingWithTildeInPath
    }
}
