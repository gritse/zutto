//
//  PushSubject.swift
//  Zutto Agent
//

import Foundation
import ZuttoPush
import ZuttoRelay

/// What a message is about, as the keeper has it in the moment the message is made: the tab,
/// its workspace, and the program in it.
nonisolated struct PushSubject: Equatable, Sendable {
    /// The catalog's id.
    let catalog: String

    let session: CatalogSession
    let workspace: CatalogWorkspace?

    /// The title its terminal has.
    let title: String?

    /// The program, as it calls itself.
    let app: String?

    /// What the tab is called: the name the person gave it, else its terminal's title, else
    /// the folder its shell is in, as the apps call it, or `nil` when the agent knows none.
    /// Of a folder with a long path its own name says more than the path's beginning.
    var tab: String? {
        let folder = session.directory.map { path in
            path.utf8.count <= PushContent.textBytes ? path : (path as NSString).lastPathComponent
        }

        return Self.text(session.name) ?? Self.text(title) ?? Self.text(folder)
    }

    /// What the tab's workspace is called, only when the person named it: "Workspace 3" says
    /// nothing on a phone.
    var workspaceName: String? {
        Self.text(workspace?.name)
    }

    /// A text as a message has it, bounded, or `nil` when there is nothing to read in it.
    private static func text(_ text: String?) -> String? {
        let kept = text.map { CatalogLimits.kept($0, bytes: PushContent.textBytes).trimmingCharacters(in: .whitespaces) }

        return kept?.isEmpty == false ? kept : nil
    }
}

nonisolated extension PushContent {
    /// The message that tells a phone of a need.
    ///
    /// - Parameters:
    ///   - secret: The phone's, which the message's name is made from.
    ///   - now: The moment it is made, in milliseconds since 1970.
    ///   - waiting: How many tabs of this machine wait for the person.
    init(_ need: PushNeed, about subject: PushSubject, secret: PushSecret, at now: Int, waiting: Int) {
        self.init(
            id: secret.messageID(session: need.session, record: need.record, state: need.state.rawValue, began: need.began),
            at: now,
            kind: PushKind(rawValue: need.state.rawValue),
            session: need.session,
            workspace: subject.workspace?.id,
            catalog: subject.catalog,
            app: subject.app,
            tab: subject.tab,
            workspaceName: subject.workspaceName,
            began: need.began,
            waiting: waiting
        )
    }

    /// The message the person asked for, to see that one arrives. Each has a name of its own.
    init(testAt now: Int, secret: PushSecret) {
        self.init(id: secret.messageID(session: "", record: "", state: PushKind.test.rawValue, began: now), at: now, kind: .test)
    }
}
