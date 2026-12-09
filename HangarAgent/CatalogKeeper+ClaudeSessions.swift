//
//  CatalogKeeper+ClaudeSessions.swift
//  Hangar Agent
//

import HangarRelay

// The Claude Code sessions that run on this Mac outside the catalog, for a Hangar to
// import (`claude_sessions`): the tracker lists every one that runs, and the keeper
// leaves out those its own sessions run, as only it knows them: one whose process is
// in the tree of a holder of the catalog's, and one whose id a session of the
// catalog has already. A listing is cancelled, with what it started, when the keeper
// closes.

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
            let ids = Set(catalog.sessions.compactMap { $0.claude?.id.lowercased() })
            let holders = Set(catalog.sessions.compactMap { holding.holder(at: $0.socket)?.pid })
            let outside = running.filter { !ids.contains($0.id.lowercased()) && !isInTree(of: holders, $0.pid) }
            let listed = outside.compactMap(CatalogLimits.kept).prefix(CatalogLimits.claudeSessions)

            return .claudeSessions(id: request.id, Array(listed), revision: catalog.revision)

        case .failure(.notFound):
            return CatalogReply(id: request.id, status: CatalogReply.claudeNotFoundStatus, message: "claude was not found on this Mac")

        case .failure(.noAnswer):
            return CatalogReply(id: request.id, status: CatalogReply.claudeNoAnswerStatus, message: "claude did not list its sessions")
        }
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
