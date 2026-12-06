//
//  SessionAgentStatus.swift
//  Hangar
//

import ServiceManagement

/// Where the launch agent that is Hangar's daemon stands with the system.
nonisolated enum SessionAgentStatus: Equatable, Sendable {
    /// The system does not have it: it was never registered, or was unregistered.
    case notRegistered

    /// It is registered, and the system runs it.
    case enabled

    /// It is registered, and the person has turned Hangar off under Login Items &
    /// Extensions: the system does not run it until they turn it on again.
    case requiresApproval

    /// What the system's status means here. One that was never registered is "not
    /// found" to the system until the first registration, and "not registered"
    /// after an unregistration: both are the same to Hangar.
    init(_ status: SMAppService.Status) {
        switch status {
        case .enabled:
            self = .enabled

        case .requiresApproval:
            self = .requiresApproval

        case .notRegistered, .notFound:
            self = .notRegistered

        @unknown default:
            self = .notRegistered
        }
    }

    /// The status in words, as `Hangar agent status` prints it.
    var words: String {
        switch self {
        case .notRegistered: "not registered"
        case .enabled: "enabled"
        case .requiresApproval: "requires approval"
        }
    }
}
