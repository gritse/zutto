//
//  CatalogKeeper+ClaudeSessions.swift
//  Hangar Agent
//

import HangarRelay

// The Claude Code sessions that run on this Mac outside the catalog, for a Hangar to
// import (`claude_sessions`): the tracker lists every one that runs, and the keeper
// leaves out those its own sessions run, as only it knows them: one whose process is
// in the tree of a holder in the sessions' folder, and one whose id a session of the
// catalog has already. Claude Code in tmux or screen started from a tab runs under
// that server, outside every holder's tree, and is listed. A listing is cancelled,
// with what it started, when the keeper closes.

extension CatalogKeeper {
    /// How far up a process's parents are followed to find a holder: deeper than
    /// any shell nests.
    nonisolated static let processTreeDepth = 64

    func claudeSessions(asked request: CatalogRequest) async -> CatalogReply {
        let tracking = reports.tracking

        reports.listingCount += 1

        let number = reports.listingCount
        let listing = Task { await tracking.running() }

        reports.listings[number] = listing

        let result = await withTaskCancellationHandler {
            await listing.value
        } onCancel: {
            listing.cancel()
        }

        reports.listings[number] = nil

        guard !isClosed else {
            return .handingOver(id: request.id)
        }

        switch result {
        case .success(let running):
            return .claudeSessions(id: request.id, outside(running), revision: catalog.revision)

        case .failure(.notFound(let folders)):
            let message = "claude was not found in " + folders.joined(separator: ", ")

            return CatalogReply(id: request.id, status: CatalogReply.claudeNotFoundStatus, message: message)

        case .failure(.noAnswer):
            return CatalogReply(id: request.id, status: CatalogReply.claudeNoAnswerStatus, message: "claude did not list its sessions")
        }
    }

    /// The sessions that run outside the catalog, each once, at most as many as a
    /// reply lists: none whose id a session of the catalog has, none in the process
    /// tree of a holder of the sessions' folder, whether the keeper knows it or not,
    /// and none whose process is gone or started after the session did, as its
    /// number is another's by now.
    private func outside(_ running: [CatalogClaudeSession]) -> [CatalogClaudeSession] {
        let ids = Set(catalog.sessions.compactMap { $0.claude.flatMap { CatalogClaude.canonical($0.id) } })
        let known = catalog.sessions.compactMap { holding.holder(at: $0.socket)?.pid }
        let scanned = (reports.holdersInFolder(socketFolder) ?? []).map(\.pid)
        let holders = Set(known + scanned)
        var listed: [CatalogClaudeSession] = []

        for session in running {
            guard let kept = CatalogLimits.kept(session), !ids.contains(kept.id), !listed.contains(where: { $0.id == kept.id }) else {
                continue
            }

            guard let pid = kept.pid, isCurrent(pid, startedAt: kept.startedAt), !isInTree(of: holders, pid) else {
                continue
            }

            listed.append(kept)

            if listed.count == CatalogLimits.claudeSessions {
                break
            }
        }

        return listed
    }

    /// Whether a process runs and started before the session it is listed with, a
    /// second's leeway given: the clocks are read apart.
    private func isCurrent(_ pid: Int32, startedAt: Int?) -> Bool {
        guard let started = reports.processStarted(pid) else {
            return false
        }

        guard let startedAt else {
            return true
        }

        return started / 1000 <= UInt64(max(startedAt, 0)) + 1000
    }

    /// Whether a process is one of the holders' or one of their descendants'.
    private func isInTree(of holders: Set<Int32>, _ pid: Int32?) -> Bool {
        var process = pid

        for _ in 0..<Self.processTreeDepth {
            guard let current = process, current > 1 else {
                return false
            }

            if holders.contains(current) {
                return true
            }

            process = reports.parentProcess(current)
        }

        return false
    }
}
