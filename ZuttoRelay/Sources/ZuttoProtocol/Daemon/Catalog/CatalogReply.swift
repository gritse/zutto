//
//  CatalogReply.swift
//  Zutto
//

import Foundation

/// What Zutto Agent answers a request on its socket, as it is written: one line of
/// JSON, with the request's `id`. What changed is not in it: that comes as events,
/// to the asker as to everyone who subscribed.
///
/// ```
/// {"agent":10,"build":"bc945e6c…","catalog":{"min_version":4,"version":4},"catalog_id":"6B1F…","daemon":3,"executable":"/Users/…/Zutto Agent","pid":412}
/// {"agent":11,"agent_version":"0.1.7","build":"11-1797289471000000","catalog":{…},"catalog_id":"6B1F…","daemon":3,"ends_at_logout":true,"executable":"/usr/local/bin/zutto-session","installed":1797289471000000,"pid":4021}
/// {"id":2,"revision":13,"status":0}
/// {"id":3,"message":"no workspace 0C1D…","status":65}
/// {"id":4,"revision":13,"sessions":[…],"status":0,"workspaces":[…]}
/// ```
///
/// Every field can be missing: an agent of another version says what it knows, and
/// what a Zutto does not know is skipped. `status` is 0, 64 for a request that is
/// not known or cannot be read, 65 for one that does not fit the catalog, or 74 for
/// a change the agent could not write to the catalog's file, or to one beside it, which
/// it then did not make.
public nonisolated struct CatalogReply: Codable, Equatable, Sendable {
    /// The request's `id`.
    public var id: Int?

    /// How the request went: 0, or what went wrong.
    public var status: Int32?

    /// What went wrong, in words, for the log.
    public var message: String?

    /// The catalog's revision once the request was applied.
    public var revision: Int?

    /// In the answer to `list`: the catalog.
    public var workspaces: [CatalogWorkspace]?
    public var sessions: [CatalogSession]?

    /// In the answer to `list` (version 2): the catalog's splits, left out when it
    /// has none.
    public var splits: [CatalogSplit]?

    /// In the answer to `list` (0.1.6): the catalog's folders, left out when it has none.
    public var folders: [CatalogFolder]?

    /// In the answer to `list` (version 4): the ids of the workspaces and the folders in
    /// one order (`Catalog.order`), left out when there are no folders.
    public var order: [String]?

    /// In the answer to `claude_sessions`: the Claude Code sessions that run on the
    /// agent's Mac outside its catalog, at most `CatalogLimits.claudeSessions`.
    public var claudeSessions: [CatalogClaudeSession]?

    /// In the answer to `push_subscribe` and `push_test` (0.1.12): how the last message to
    /// the phone went.
    public var push: CatalogPushReport?

    /// In the answer to `hello`: what the daemon speaks on its per-build socket
    /// (`DaemonReply.daemon`), which build of Zutto Agent it runs, its process and
    /// its program, as `DaemonReply` says them.
    public var daemon: Int?
    public var build: String?
    public var pid: Int32?
    public var executable: String?

    /// In the answer to `hello`: the agent's build number (`CFBundleVersion`), which
    /// decides who keeps the catalog when two agents meet.
    public var agent: Int?

    /// In the answer to `hello` (0.1.7): the release the agent is of, as `0.1.7`, for the
    /// person to read. Nothing compares it, and an agent that does not know it leaves it out.
    public var agentVersion: String?

    /// In the answer to `hello`: when the agent's copy was installed, in
    /// microseconds since 1970, which orders two of the same number
    /// (`AgentOrder`).
    public var installed: Int?

    /// In the answer to `hello`: which versions of the catalog's protocol it speaks.
    public var catalog: CatalogVersion?

    /// In the answer to `hello`: which catalog it keeps (`Catalog.id`).
    public var catalogID: String?

    /// In the answer to `hello`, from the agent of a Linux machine alone: `true` when
    /// its sessions end once the person logs out there (`LogoutFate`), and left out
    /// otherwise, also when that is not known.
    public var endsAtLogout: Bool?

    public init(id: Int? = nil, status: Int32? = nil, message: String? = nil, revision: Int? = nil) {
        self.id = id
        self.status = status
        self.message = message
        self.revision = revision
    }

    /// The status of a request that names what the catalog does not have, or asks
    /// for what does not fit it.
    public static let notApplicableStatus = EX_DATAERR

    /// The status of a change that was not made, because the catalog's file could not
    /// be written.
    public static let cannotWriteStatus = EX_IOERR

    /// The status of a change that was not made, because the agent hands the catalog
    /// over to a newer one (`retire`): it is asked again of the one that answers
    /// next on the agent's socket.
    public static let handingOverStatus = EX_PROTOCOL

    /// The answer to `claude_sessions` when no `claude` is found on the agent's Mac.
    public static let claudeNotFoundStatus = EX_UNAVAILABLE

    /// The answer to `claude_sessions` when `claude` could not be run, did not
    /// answer in time, or printed what cannot be read.
    public static let claudeNoAnswerStatus = EX_TEMPFAIL

    /// What `daemon` says in the answer to a `hello` on the agent's socket.
    public static let daemonVersion = 3

    /// - Parameter version: The release the agent is of (`agentVersion`).
    public static func hello(
        build: ProgramBuild?,
        pid: pid_t,
        executable: String,
        order: AgentOrder?,
        catalog: String,
        version: String? = nil
    ) -> CatalogReply {
        var reply = CatalogReply()

        reply.daemon = daemonVersion
        reply.build = build?.text
        reply.pid = pid
        reply.executable = executable
        reply.agent = order?.number
        reply.agentVersion = version
        reply.installed = order?.installed
        reply.catalog = .current
        reply.catalogID = catalog

        return reply
    }

    /// The answer to a request that was done, with the revision it left the catalog
    /// at.
    public static func done(id: Int?, revision: Int) -> CatalogReply {
        CatalogReply(id: id, status: SessionExitStatus.done, revision: revision)
    }

    /// The answer to `list`.
    public static func list(id: Int?, _ catalog: Catalog) -> CatalogReply {
        var reply = done(id: id, revision: catalog.revision)

        reply.workspaces = catalog.workspaces
        reply.sessions = catalog.sessions
        reply.splits = catalog.splits.isEmpty ? nil : catalog.splits
        reply.folders = catalog.folders.isEmpty ? nil : catalog.folders
        reply.order = catalog.order

        return reply
    }

    /// The answer to `claude_sessions`.
    public static func claudeSessions(id: Int?, _ sessions: [CatalogClaudeSession], revision: Int) -> CatalogReply {
        var reply = done(id: id, revision: revision)

        reply.claudeSessions = sessions

        return reply
    }

    /// The answer to `push_subscribe` and `push_test`.
    public static func push(id: Int?, _ report: CatalogPushReport, revision: Int) -> CatalogReply {
        var reply = done(id: id, revision: revision)

        reply.push = report

        return reply
    }

    /// The answer to what cannot be read, or asks for something the agent does not
    /// know.
    public static func refused(id: Int?, _ message: String? = nil) -> CatalogReply {
        CatalogReply(id: id, status: SessionExitStatus.usage, message: message)
    }

    /// The answer to what names something the catalog does not have, or does not
    /// fit it.
    public static func notApplicable(id: Int?, _ message: String) -> CatalogReply {
        CatalogReply(id: id, status: notApplicableStatus, message: message)
    }

    /// The answer to a change that was not made, because the catalog's file could
    /// not be written.
    public static func cannotWrite(id: Int?, _ message: String = "the catalog's file could not be written") -> CatalogReply {
        CatalogReply(id: id, status: cannotWriteStatus, message: message)
    }

    /// The answer to a change that was not made, because the agent hands the
    /// catalog over.
    public static func handingOver(id: Int?) -> CatalogReply {
        CatalogReply(id: id, status: handingOverStatus, message: "the agent hands the catalog over to a newer one: ask again")
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case status
        case message
        case revision
        case workspaces
        case sessions
        case splits
        case folders
        case order
        case claudeSessions = "claude_sessions"
        case push
        case daemon
        case build
        case pid
        case executable
        case agent
        case agentVersion = "agent_version"
        case installed
        case catalog
        case catalogID = "catalog_id"
        case endsAtLogout = "ends_at_logout"
    }
}
