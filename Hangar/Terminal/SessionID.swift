//
//  SessionID.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Which session a tab runs in: what the tab keeps between launches to find its
/// session again.
///
/// It is not the tab's id. A tab's id is its place in a window, which another layout
/// has too, and which changes when the tab moves to another workspace. The session
/// stays the same one.
nonisolated struct SessionID: Hashable, Sendable {
    /// The build that started the session, in whose folder its socket is.
    let build: SessionBuild

    /// What the session's socket is named by.
    let uuid: UUID

    /// The session's name for a log.
    var name: String {
        uuid.uuidString
    }
}
