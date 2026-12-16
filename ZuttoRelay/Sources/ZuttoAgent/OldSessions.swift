//
//  OldSessions.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// The sessions a Zutto before the catalog left on a Linux machine, which the agent
/// ends once, the first time it keeps the catalog there: each Zutto drops their tabs
/// from its layout, so nothing would ever find them again.
///
/// They are this user's holders that serve a socket directly in the folder of the
/// sessions asked for by name (`/tmp/zutto-<uid>/`), whose name is the one that
/// Zutto's model gave its tabs there for the agent's kind: `zutto-<UUID>` for the
/// person's own agent, `zutto-debug-<UUID>` for a Debug Zutto's (`debug`), and none
/// for another kind, which no Zutto of that model had. Each is told to end, killed
/// when the same process is still there after a holder's end time, and its socket is
/// removed; then the mark beside the catalog says it was done, and no later start
/// looks again. There is no grace by age: ending them is the intent. A look that
/// cannot tell what runs writes no mark, and the next start tries again.
///
/// What is listed and how a process is signalled are handed in, so that a test plays
/// both.
@MainActor
struct OldSessions {
    /// The folder the old sessions' sockets are in.
    let folder: String

    /// What their sockets' names begin with, before a UUID, or `nil` when the kind
    /// had none.
    let prefix: String?

    /// The mark that they were ended.
    let mark: String

    let log: SessionLog

    /// The holders that serve a socket in a folder, or `nil` when that cannot be
    /// told (`ProgramProcesses.holders(inside:)`).
    var holders: (String) -> [HolderProcess]? = { ProgramProcesses.holders(inside: $0) }

    /// Sends a holder a signal.
    var signal: (HolderProcess, Int32) -> Void = { holder, number in
        kill(holder.pid, number)
    }

    /// Whether the process of a holder is still the one that was listed.
    var stillRuns: (HolderProcess) -> Bool = { $0.runs }

    /// How long a holder has after it was told to end.
    var endTime = HolderProcess.endTime

    /// What came of a start's look.
    enum Outcome: Equatable {
        /// The mark was there: nothing was looked at.
        case endedBefore

        /// This many were ended, and the mark is there now.
        case ended(Int)

        /// What runs could not be told: nothing was ended, and no mark written.
        case cannotTell
    }

    /// The old sessions of an agent's places.
    init(places: LinuxAgentPlaces, log: SessionLog) {
        self.init(folder: places.userFolder, prefix: Self.prefix(of: places.kind), mark: places.oldSessionsMark, log: log)
    }

    init(folder: String, prefix: String?, mark: String, log: SessionLog) {
        self.folder = folder
        self.prefix = prefix
        self.mark = mark
        self.log = log
    }

    /// What the old model's sessions of a kind of agent were named by, before their
    /// UUID (`SessionBuild.folder` and a dash), or `nil` when it had none.
    nonisolated static func prefix(of kind: AgentKind) -> String? {
        switch kind {
        case .usual: SessionBuild.release.folder + "-"
        case .debug: SessionBuild.debug.folder + "-"
        default: nil
        }
    }

    /// Whether a socket is an old session's: directly in the folder, and named by the
    /// prefix and a UUID.
    nonisolated static func isOld(_ socket: String, in folder: String, prefix: String) -> Bool {
        guard SessionSocket.folder(of: socket) == folder, let slash = socket.lastIndex(of: "/") else {
            return false
        }

        let name = socket[socket.index(after: slash)...]

        guard name.hasPrefix(prefix) else {
            return false
        }

        return UUID(uuidString: String(name.dropFirst(prefix.count))) != nil
    }

    /// Ends the old sessions, unless the mark says they were ended before.
    @discardableResult
    func endOnce() async -> Outcome {
        guard !FileManager.default.fileExists(atPath: mark) else {
            return .endedBefore
        }

        var old: [HolderProcess] = []

        if let prefix {
            guard let listed = holders(folder) else {
                log.notice("The sessions of a Zutto before the catalog could not be looked for: the next start looks again")

                return .cannotTell
            }

            old = listed.filter { Self.isOld($0.socket, in: folder, prefix: prefix) }
        }

        await end(old)

        for holder in old {
            unlink(holder.socket)
        }

        writeMark()

        if !old.isEmpty {
            log.notice("Ended \(old.count) sessions of a Zutto before the catalog, whose tabs no Zutto shows any more")
        }

        return .ended(old.count)
    }

    /// Tells every holder to end, and kills those still there after the end time.
    private func end(_ holders: [HolderProcess]) async {
        guard !holders.isEmpty else {
            return
        }

        for holder in holders {
            signal(holder, SIGTERM)
        }

        let deadline = ContinuousClock.now + endTime

        while holders.contains(where: stillRuns), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }

        for holder in holders where stillRuns(holder) {
            log.error("The old session's holder of \(holder.socket), process \(holder.pid), did not end in time, and is killed")
            signal(holder, SIGKILL)
        }
    }

    /// Writes the mark, beside the catalog, whose folder is there once it is served.
    private func writeMark() {
        let folder = (mark as NSString).deletingLastPathComponent

        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        guard FileManager.default.createFile(atPath: mark, contents: Data(), attributes: [.posixPermissions: 0o600]) else {
            log.error("The mark that the old sessions were ended could not be written at \(mark): the next start looks again")

            return
        }
    }
}
