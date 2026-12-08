//
//  CatalogReconciler+Verdict.swift
//  Hangar Agent
//

import HangarRelay

// What becomes of one socket's session, holder and file, decided from what the
// catalog has, what runs and what is on the disk, as a table. Nothing here looks at
// the system: the reconciler finds the facts (`CatalogReconciler.swift`) and carries
// the verdict out.

nonisolated extension CatalogReconciler {
    /// What the catalog has at a socket.
    enum Entry: Equatable, Sendable {
        case none

        /// A session of a workspace, whose holder runs.
        case running

        /// A session that no workspace has, which the per-build socket's `start`
        /// made, and that nothing can start again.
        case runningUnfiled

        /// A session whose holder ended: its tab is kept.
        case ended
    }

    /// A holder of this agent's program that serves the socket.
    enum Holder: Equatable, Sendable {
        case none

        /// The agent is starting it now.
        case starting

        /// The agent told it to end, and waits for its end.
        case ending

        /// One that started within the grace: one whose start is on its way.
        case young

        /// One that has run for longer.
        case settled
    }

    /// The socket's file.
    enum SocketFile: Equatable, Sendable {
        case none

        /// Made within the grace: a holder may be making it.
        case young

        /// A holder of this agent's, or a session of another Hangar's program,
        /// serves it, whether its file is there or not. Asked before its age.
        case inUse

        /// Nothing serves it.
        case stale
    }

    /// What is done.
    enum Verdict: Equatable, Sendable {
        case leave

        /// Watch the holder for its end: one a daemon before this one started.
        case adopt

        /// The session's holder is gone: `session_ended`.
        case endSession

        /// An unfiled session's holder is gone: `session_closed`.
        case closeSession

        /// The session was ended, and its holder runs: `session_restarted`, and
        /// the holder is watched.
        case restartSession

        /// A holder that no session has: told to end (SIGTERM, then SIGKILL), and
        /// its socket's file removed.
        case endHolder

        /// A holder that no session has, left as it is: the catalog started without
        /// a file, so it may be a session of one that was lost. Said in the log.
        case spareHolder
    }

    /// | Catalog | Holder | File | Verdict |
    /// |---|---|---|---|
    /// | any | starting or ending | | leave |
    /// | running, or unfiled | young or settled | | adopt |
    /// | running | none | in use by another | leave |
    /// | running | none | none, young or stale | end the session |
    /// | unfiled | none | in use by another | leave |
    /// | unfiled | none | none, young or stale | close the session |
    /// | ended | settled | | restart the session, and adopt |
    /// | ended | none or young | | leave |
    /// | none | settled | | end the holder; spare it when the catalog started without a file |
    /// | none | none or young | | leave |
    static func verdict(_ entry: Entry, _ holder: Holder, file: SocketFile, startedWithoutFile: Bool) -> Verdict {
        switch (entry, holder) {
        case (_, .starting), (_, .ending):
            .leave

        case (.running, .young), (.running, .settled), (.runningUnfiled, .young), (.runningUnfiled, .settled):
            .adopt

        case (.running, .none):
            file == .inUse ? .leave : .endSession

        case (.runningUnfiled, .none):
            file == .inUse ? .leave : .closeSession

        case (.ended, .settled):
            .restartSession

        case (.ended, .none), (.ended, .young):
            .leave

        case (.none, .settled):
            startedWithoutFile ? .spareHolder : .endHolder

        case (.none, .none), (.none, .young):
            .leave
        }
    }

    /// Whether the socket's file is removed: one that nothing serves, made before
    /// the grace, with no holder of the agent's on it. Whose session it was does not
    /// count.
    static func removesSocket(_ holder: Holder, file: SocketFile) -> Bool {
        holder == .none && file == .stale
    }
}
