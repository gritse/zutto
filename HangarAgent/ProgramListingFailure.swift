//
//  ProgramListingFailure.swift
//  Hangar Agent
//

/// Why the sessions of a program that run on this Mac could not be listed for an
/// import (`SessionProgramTracking.running()`): each is a status of the answer to
/// `claude_sessions`.
nonisolated enum ProgramListingFailure: Error, Equatable {
    /// The program is not found in any of these folders.
    case notFound(searched: [String])

    /// It could not be run, did not answer in time, or printed what cannot be read.
    case noAnswer
}
