//
//  SessionAgentError.swift
//  Hangar
//

import Foundation
import ServiceManagement

/// Why the launch agent could not be registered, unregistered or started again.
nonisolated enum SessionAgentError: Error, Equatable {
    /// The system has it registered already.
    case alreadyRegistered

    /// The person has turned Hangar off under Login Items & Extensions: the system
    /// does not start the agent.
    case deniedByThePerson

    /// Anything else, as the system worded it.
    case failed(reason: String)

    /// What an error of the system's service management means here.
    init(_ error: any Error) {
        let error = error as NSError

        switch error.code {
        case kSMErrorAlreadyRegistered:
            self = .alreadyRegistered

        case kSMErrorLaunchDeniedByUser:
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
