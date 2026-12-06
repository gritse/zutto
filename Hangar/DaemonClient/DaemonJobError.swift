//
//  DaemonJobError.swift
//  Hangar
//

/// Why a copy of Hangar Agent or its launch agent could not be made, started or taken
/// away.
nonisolated enum DaemonJobError: Error, Equatable {
    /// The agent could not be copied, or its launch agent's file written, for this
    /// reason.
    case copy(reason: String)

    /// `launchctl` failed to do what it was asked, and said this.
    case launchctl(reason: String)

    /// The copy could not be removed, for this reason.
    case removal(reason: String)

    /// The failure in words, for the log and the notice.
    var message: String {
        switch self {
        case .copy(let reason): "Hangar Agent could not be copied: \(reason)"
        case .launchctl(let reason): reason
        case .removal(let reason): "the copy could not be removed: \(reason)"
        }
    }
}
