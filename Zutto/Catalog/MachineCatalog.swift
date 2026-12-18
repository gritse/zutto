//
//  MachineCatalog.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// What the window knows of one machine's catalog: where it is with the agent, the
/// catalog as the agent told it, and the changes it asked for that are not answered
/// yet.
///
/// The window shows `view`: the agent's catalog with the changes on their way laid
/// over it, so that a new workspace or tab is there at once, and stays there through a
/// snapshot that comes before its event. The agent's event settles a change, and its
/// reply takes it off the list; a change made again is done with no event, so laying
/// one over a catalog that has it already changes nothing.
nonisolated struct MachineCatalog: Equatable, Sendable {
    var phase = CatalogPhase.connecting

    /// The catalog as the agent told it, followed event by event (`Catalog.follow`),
    /// with its id and revision. `nil` until the first snapshot.
    var mirror: Catalog?

    /// What the agent tells beside the catalog, kept beside the mirror and outside
    /// what the window asked for: what the programs in its sessions reported, the
    /// titles of their terminals, and what runs in them, by the session's id. A
    /// session that reported nothing, has no title, or was not looked at is not in
    /// them.
    var statuses: [String: [CatalogProgramStatus]] = [:]
    var titles: [String: String] = [:]
    var facts: [String: CatalogFacts] = [:]

    /// How many times in a row the agent was tried again by itself after a wait that
    /// grows, and after a hand-over, since a connection last stayed (`CatalogRetry`).
    var retries = 0
    var handOvers = 0

    /// The changes asked for and not answered yet, by the request's id.
    var pending: [Int: CatalogRequest] = [:]

    /// The id of the `subscribe` whose reply is awaited, if any.
    var subscription: Int?

    /// The id of the `claude_sessions` whose reply the import awaits, if any: asked
    /// again on a new connection, with the same id, as a change is.
    var claudeListing: Int?

    /// Whether a `subscribe` from 0 was asked and its snapshot is awaited: the
    /// events that come before it are not followed, and ask for no other.
    var awaitsSnapshot = false

    /// Whether the window is to ask for a first workspace, when it shows none: once
    /// each time the agent turns `ready`.
    var firstWorkspaceDue = false

    /// What the agent said of the last change it refused, until one is done.
    var refusal: String?

    /// How many requests were asked on this machine: the next has the next number.
    /// A request asked again after a reconnection keeps its number.
    var asked = 0

    /// What the ids this window makes for the catalog start from: a UUID the handler
    /// made when it first connected, so that the reducer makes ids without randomness
    /// and no two windows make the same.
    var seed: UUID?

    /// How many ids were made from `seed`.
    var made = 0

    /// The build whose folder the sessions' sockets are in.
    var build: SessionBuild?

    /// Whether the agent said, when it was last connected, that the sessions on its
    /// machine end when the person logs out there.
    var endsAtLogout = false

    /// The sessions from before an update that were all started again or gone before
    /// the agent told facts of each, as one whose holder was slow to end and whose
    /// restart came before its next look: the clean-up of the copies is owed until
    /// it does (`dueCleanUp(afterSessionsFromBeforeAnUpdate:)`).
    var cleanUpOwed: Set<String> = []

    /// The machines logged in to from the sessions the window asked for "Log In…",
    /// by session: the line is entered once its holder listens and its tab is
    /// attached.
    var logIns: [String: RemoteMachine] = [:]

    /// The lines to enter in the tabs of sessions the window asked for with one, as
    /// the one that starts Claude Code to configure Zutto, by session: entered once
    /// its holder listens and its tab is attached, as a login line is.
    var lines: [String: String] = [:]

    /// The sessions of a machine's tabs that are attached, the one attached last at the
    /// end: the first is let go of when too many are (`attachingOnMachines`).
    var attachOrder: [String] = []

    /// The catalog the window shows: the agent's, with the changes on their way laid
    /// over it in the order they were asked. `nil` until the first snapshot.
    var view: Catalog? {
        guard var view = mirror else {
            return nil
        }

        for id in pending.keys.sorted() {
            if let request = pending[id] {
                _ = view.apply(request, socketFolder: "")
            }
        }

        return view
    }

    /// The sessions that run on the program of the Zutto Agent from before an update,
    /// as the agent's facts say (`CatalogFacts.outdated`).
    var outdatedSessions: [CatalogSession] {
        mirror?.sessions.filter { $0.state == .running && facts[$0.id]?.outdated == true } ?? []
    }

    /// The sessions the agent ended to start them again at once under its own
    /// program (`CatalogEndReason.renewing`).
    var renewingSessions: [CatalogSession] {
        mirror?.sessions.filter { $0.state == .ended && $0.endReason == .renewing } ?? []
    }

    /// The sessions that run on the Zutto Agent from before an update, or are being
    /// started again from it: its copy is kept meanwhile.
    var sessionsLeftFromBeforeAnUpdate: Set<String> {
        Set((outdatedSessions + renewingSessions).map(\.id))
    }

    /// Whether these sessions, left from before an update a moment ago, are done with
    /// it, and none is left: each is gone from the catalog, or runs with facts the
    /// agent told of it that do not say `outdated`. One whose facts are not told, as
    /// before a new agent's first look, may still be from before an update.
    func isDone(withSessionsFromBeforeAnUpdate sessions: Set<String>) -> Bool {
        guard let mirror, !sessions.isEmpty, sessionsLeftFromBeforeAnUpdate.isEmpty else {
            return false
        }

        return sessions.allSatisfy { id in
            guard let session = mirror.session(id) else {
                return true
            }

            return session.state == .running && facts[id] != nil
        }
    }

    /// Whether the copies are to be cleaned up after a change, given the sessions that
    /// were left from before an update before it: when these and those whose clean-up
    /// is owed are done with it. When none is left but one is not done yet, as one
    /// restarted before the agent's look, the clean-up is owed until a later change
    /// finds them done.
    mutating func dueCleanUp(afterSessionsFromBeforeAnUpdate before: Set<String>) -> Bool {
        let sessions = before.union(cleanUpOwed)

        if isDone(withSessionsFromBeforeAnUpdate: sessions) {
            cleanUpOwed = []

            return true
        }

        if sessionsLeftFromBeforeAnUpdate.isEmpty {
            cleanUpOwed = sessions
        }

        return false
    }

    /// Whether the sessions from before an update were asked to be started again,
    /// and the agent has not answered yet.
    var isAskedToRenew: Bool {
        pending.values.contains(where: Self.renews)
    }

    /// Whether a request asks for the sessions from before an update to be started
    /// again (`CatalogRequest.restartOutdated`): it names none, so which they are is
    /// the agent's to say, and one left unanswered is not asked of the next agent.
    static func renews(_ request: CatalogRequest) -> Bool {
        request.ask == CatalogRequest.restartWord && request.outdated == true && request.session == nil
    }

    /// Whether a session's holder is being started at the window's request: its
    /// `create` or `restart` is not answered yet. It is attached once it is.
    func isStarting(_ session: String) -> Bool {
        pending.values.contains { request in
            request.session == session && (request.ask == CatalogRequest.createWord || request.ask == CatalogRequest.restartWord)
        }
    }

    /// A new id for the catalog, a UUID as uppercase text, or `nil` before the first
    /// connection.
    mutating func makeID() -> String? {
        guard let seed else {
            return nil
        }

        made += 1

        var bytes = seed.uuid
        let count = withUnsafeBytes(of: UInt64(made).bigEndian, Array.init)

        withUnsafeMutableBytes(of: &bytes) { raw in
            for (index, byte) in count.enumerated() {
                raw[8 + index] ^= byte
            }
        }

        return UUID(uuid: bytes).uuidString
    }

    /// The ids of the first workspace and its session that a window asks for in an
    /// empty catalog, made from the catalog's id, so that two windows on one empty
    /// catalog ask for the same, and the second is done with no event.
    var firstIDs: (workspace: String, session: String)? {
        guard let id = mirror.flatMap({ UUID(uuidString: $0.id) }) else {
            return nil
        }

        var workspace = id.uuid
        var session = id.uuid

        workspace.0 ^= 0x01
        session.0 ^= 0x02

        return (UUID(uuid: workspace).uuidString, UUID(uuid: session).uuidString)
    }

    /// Asks for a change: it gets the next number and waits for its reply among the
    /// pending ones.
    mutating func ask(_ make: (Int) -> CatalogRequest) -> CatalogRequest {
        asked += 1

        let request = make(asked)

        pending[asked] = request

        return request
    }

    /// Asks for every change after the revision the window has, or for a snapshot
    /// with `since` 0.
    mutating func subscribe(since: Int) -> CatalogRequest {
        asked += 1
        subscription = asked
        awaitsSnapshot = since == 0

        return .subscribe(id: asked, since: since, catalog: since == 0 ? nil : mirror?.id)
    }
}
