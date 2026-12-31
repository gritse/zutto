//
//  MachineCatalog.swift
//  Zutto
//

import Foundation
import ZuttoProtocol

/// What the window knows of one machine's catalog: where it is with the agent, the
/// catalog as the agent told it, and the changes it asked for that are not answered
/// yet.
///
/// The window shows `view`: the agent's catalog with the changes on their way laid
/// over it, so that a new workspace or tab is there at once, and stays there through a
/// snapshot that comes before its event. The agent's event settles a change, and its
/// reply takes it off the list; a change made again is done with no event, so laying
/// one over a catalog that has it already changes nothing.
public nonisolated struct MachineCatalog: Equatable, Sendable {
    public internal(set) var phase = CatalogPhase.connecting

    /// The catalog as the agent told it, followed event by event (`Catalog.follow`),
    /// with its id and revision. `nil` until the first snapshot.
    public internal(set) var mirror: Catalog?

    /// What the agent tells beside the catalog, kept beside the mirror and outside
    /// what the window asked for: what the programs in its sessions reported, the
    /// titles of their terminals, and what runs in them, by the session's id. A
    /// session that reported nothing, has no title, or was not looked at is not in
    /// them.
    public internal(set) var statuses: [String: [CatalogProgramStatus]] = [:]
    public internal(set) var titles: [String: String] = [:]
    public internal(set) var facts: [String: CatalogFacts] = [:]

    /// How far this app heard what programs there report: the mark of the last event it took that
    /// says so (`CatalogEvent.mark`), to be given back in what the app says of itself
    /// (`CatalogClient.Heard`). It stays when the connection ends, as it is as true then. `nil`
    /// for an agent that gives none.
    public internal(set) var mark: String?

    /// Which Zutto's window shows a session, as the agent said last on the connection
    /// there is, by the session's id; none for a session nobody shows. The rules of an
    /// open tab go by each word as it comes (`CatalogChanges.shownElsewhere`), never by
    /// this: it can be a few seconds old, or be about this app's own lost connection. It
    /// is for saying at once what a session is about to answer
    /// (`isShown(_:byAnotherThan:)`).
    var windows: [String: String] = [:]

    /// How many times in a row the agent was tried again by itself after a wait that
    /// grows, and after a hand-over, since a connection last stayed (`CatalogRetry`).
    var retries = 0
    var handOvers = 0

    /// How many more tries wait no longer than `CatalogRetry.longestAfterWake`, as this
    /// Mac woke and its network may take a moment: none again once the machine is
    /// connected to, or its connection was found to have survived.
    var quickTries = 0

    /// What is known of the way to the machine beside what its agent says, which is the
    /// phase's: `nil` while nothing is.
    var way: Way?

    /// Whether nothing comes over the connection any more.
    public var isSuspected: Bool {
        way == .suspected
    }

    /// What the connection to a machine showed, whatever the machine's agent does.
    enum Way: Equatable, Sendable {
        /// Nothing comes over it (`CatalogAction.suspected`).
        case suspected

        /// It is there (`CatalogAction.reached`), and the agent does not answer over it.
        case open
    }

    /// The changes asked for and not answered yet, by the request's id.
    public internal(set) var pending: [Int: CatalogRequest] = [:]

    /// The id of the `subscribe` whose reply is awaited, if any.
    public internal(set) var subscription: Int?

    /// The id of the `claude_sessions` whose reply the import awaits, if any: asked
    /// again on a new connection, with the same id, as a change is.
    public var claudeListing: Int?

    /// Whether a `subscribe` from 0 was asked and its snapshot is awaited: the
    /// events that come before it are not followed, and ask for no other.
    var awaitsSnapshot = false

    /// Whether the app left the machine (`CatalogAction.left`) and is not back at it:
    /// its agent is not connected to and no other action is taken, whatever arrives,
    /// until `returned`, which connects only what `left` let go. Never set for a
    /// machine whose way waits for the person, which the return is not to try, nor
    /// by an app that is never left, as the Mac's.
    var isLeft = false

    /// Whether the window is to ask for a first workspace, when it shows none: once
    /// each time the agent turns `ready`.
    public var firstWorkspaceDue = false

    /// What the agent said of the last change it refused, until one is done.
    public internal(set) var refusal: String?

    /// How many requests were asked on this machine: the next has the next number.
    /// A request asked again after a reconnection keeps its number.
    public var asked = 0

    /// What the ids this window makes for the catalog start from: a UUID the handler
    /// made when it first connected, so that the reducer makes ids without randomness
    /// and no two windows make the same.
    var seed: UUID?

    /// How many ids were made from `seed`.
    var made = 0

    /// The build whose folder the sessions' sockets are in.
    public internal(set) var build: SessionBuild?

    /// What the agent said of itself when it was last connected, or `nil` before it ever
    /// was.
    public internal(set) var greeting: AgentGreeting?

    /// The sessions from before an update that were all started again or gone before
    /// the agent told facts of each, as one whose holder was slow to end and whose
    /// restart came before its next look: the clean-up of the copies is owed until
    /// it does (`dueCleanUp(afterSessionsFromBeforeAnUpdate:)`).
    var cleanUpOwed: Set<String> = []

    /// The lines to enter in the tabs of sessions the window asked for with one, as
    /// the one that starts Claude Code to configure Zutto, by session: entered once
    /// its holder listens and its tab is attached, as a login line is.
    public var lines: [String: String] = [:]

    /// The sessions of a machine's tabs that are attached, the one attached last at the
    /// end: the first is let go of when too many are (`attachingOnMachines`).
    public var attachOrder: [String] = []

    /// The catalog the window shows: the agent's, with the changes on their way laid
    /// over it in the order they were asked. `nil` until the first snapshot.
    public var view: Catalog? {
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
    public var outdatedSessions: [CatalogSession] {
        mirror?.sessions.filter { $0.state == .running && facts[$0.id]?.outdated == true } ?? []
    }

    /// The sessions the agent ended to start them again at once under its own
    /// program (`CatalogEndReason.renewing`).
    public var renewingSessions: [CatalogSession] {
        mirror?.sessions.filter { $0.state == .ended && $0.endReason == .renewing } ?? []
    }

    /// The sessions that run on the Zutto Agent from before an update, or are being
    /// started again from it: its copy is kept meanwhile.
    public var sessionsLeftFromBeforeAnUpdate: Set<String> {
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
    public mutating func dueCleanUp(afterSessionsFromBeforeAnUpdate before: Set<String>) -> Bool {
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
    public var isAskedToRenew: Bool {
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
    public func isStarting(_ session: String) -> Bool {
        pending.values.contains { request in
            request.session == session && (request.ask == CatalogRequest.createWord || request.ask == CatalogRequest.restartWord)
        }
    }

    /// A new id for the catalog, a UUID as uppercase text, or `nil` before the first
    /// connection.
    public mutating func makeID() -> String? {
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
    public var firstIDs: (workspace: String, session: String)? {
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
    public mutating func ask(_ make: (Int) -> CatalogRequest) -> CatalogRequest {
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
