//
//  CopyLinks.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// What the daemon of a copy of Zutto Agent on a Mac points at itself once it keeps
/// the catalog: the stable link (`StableLink`), through which Zutto on another Mac
/// reaches whoever keeps it, and the launch agent that starts the copy at login
/// (`LoginJob`). Either is left as it is when there is none.
nonisolated struct CopyLinks: KeeperLinks {
    let link: String?
    let loginJob: LoginJob?

    func point(at program: String, log: SessionLog) {
        if let link {
            do throws(StableLink.Failure) {
                try StableLink.point(link, at: program)
            } catch {
                log.error("The link \(link) could not be pointed at \(program): \(error.message)")
            }
        }

        if let loginJob {
            do throws(LoginJob.Failure) {
                try loginJob.point()
                log.notice("The copy starts at login: \(loginJob.file)")
            } catch {
                log.error("The copy cannot be made to start at login: \(error)")
            }
        }
    }

    func removeLoginJobs(log: SessionLog) {
        for file in loginJob?.files ?? [] {
            try? FileManager.default.removeItem(atPath: file)
            log.notice("Zutto Agent no longer starts at login: \(file)")
        }
    }
}
