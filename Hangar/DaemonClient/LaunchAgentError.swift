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
    /// has the agent and does not start it. With the system's words.
    case deniedByThePerson(reason: String)

    /// The system did not permit the agent to be registered, as it does not while
    /// the person has Hangar turned off under Login Items & Extensions. With the
    /// system's words.
    case notPermitted(reason: String)

    /// Anything else, as the system worded it.
    case failed(reason: String)

    /// What an error of the system's service management means here. A code is
    /// read only in that domain: the same number means something else in another.
    ///
    /// With Hangar turned off under Background App Activity, registering an agent
    /// the system does not have fails with code 1, "Operation not permitted" (seen
    /// on macOS 27.2): the system's `EPERM`, for which the service management has
    /// no name of its own. The agent is then not registered, unlike with the named
    /// code, and it is the person's refusal all the same.
    init(_ error: any Error) {
        let error = error as NSError
        let reason = "\(error.localizedDescription) (\(error.domain) \(error.code))"

        switch (error.domain, error.code) {
        case (SMAppServiceErrorDomain, kSMErrorAlreadyRegistered):
            self = .alreadyRegistered

        case (SMAppServiceErrorDomain, kSMErrorLaunchDeniedByUser):
            self = .deniedByThePerson(reason: reason)

        case (SMAppServiceErrorDomain, Int(EPERM)):
            self = .notPermitted(reason: reason)

        default:
            self = .failed(reason: reason)
        }
    }

    /// The failure in words, for the log.
    var message: String {
        switch self {
        case .alreadyRegistered:
            "the agent is registered already"

        case .deniedByThePerson(let reason):
            "the agent is registered, and Hangar's background activity is turned off in System Settings: \(reason)"

        case .notPermitted(let reason):
            "the system did not permit the agent, as it does not while Hangar's background activity is turned off in System Settings: \(reason)"

        case .failed(let reason):
            reason
        }
    }
}
