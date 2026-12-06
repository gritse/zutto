//
//  LaunchAgentError.swift
//  Hangar
//

import Foundation
import ServiceManagement

/// Why the launch agent could not be registered, unregistered or started again.
nonisolated enum LaunchAgentError: Error, Equatable {
    /// The system has it registered already.
    case alreadyRegistered

    /// The person has turned Hangar off under Login Items & Extensions: the system
    /// does not start the agent.
    case deniedByThePerson

    /// Anything else, as the system worded it.
    case failed(reason: String)

    /// What an error of the system's service management means here. A code is
    /// read only in that domain: the same number means something else in another.
    ///
    /// With Hangar turned off under Background App Activity, registering an agent
    /// the system does not have fails with code 1, "Operation not permitted" (seen
    /// on macOS 27.2): the system's `EPERM`, for which the service management has
    /// no name of its own. It is the person's refusal as the named code is.
    init(_ error: any Error) {
        let error = error as NSError

        switch (error.domain, error.code) {
        case (SMAppServiceErrorDomain, kSMErrorAlreadyRegistered):
            self = .alreadyRegistered

        case (SMAppServiceErrorDomain, kSMErrorLaunchDeniedByUser), (SMAppServiceErrorDomain, Int(EPERM)):
            self = .deniedByThePerson

        default:
            self = .failed(reason: "\(error.localizedDescription) (\(error.domain) \(error.code))")
        }
    }

    /// The failure in words, for the log.
    var message: String {
        switch self {
        case .alreadyRegistered:
            "the agent is registered already"

        case .deniedByThePerson:
            "Hangar's background activity is turned off in System Settings"

        case .failed(let reason):
            reason
        }
    }
}
