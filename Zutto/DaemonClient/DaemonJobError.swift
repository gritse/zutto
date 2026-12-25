//
//  DaemonJobError.swift
//  Zutto
//

/// Why a copy of Zutto Agent or its launch agent could not be made, started or taken
/// away.
nonisolated enum DaemonJobError: Error, Equatable {
    /// The agent could not be copied, or its launch agent's file written, for this
    /// reason.
    case copy(reason: String)

    /// `launchctl` failed to do what it was asked, and said this.
    case launchctl(reason: String)

    /// The copy could not be removed, for this reason.
    case removal(reason: String)

    /// The stable link could not be pointed at a copy.
    case link(reason: String)

    /// A copy's login job could not be put where it starts at login.
    case loginJob(reason: String)

    /// The failure in words, for the log and the notice.
    var message: String {
        switch self {
        case .copy(let reason): "Zutto Agent could not be copied: \(reason)"
        case .launchctl(let reason): reason
        case .removal(let reason): "the copy could not be removed: \(reason)"
        case .link(let reason): "the link to Zutto Agent could not be made: \(reason)"
        case .loginJob(let reason): "Zutto Agent could not be made to start at login: \(reason)"
        }
    }
}
