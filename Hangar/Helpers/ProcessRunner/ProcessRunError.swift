//
//  ProcessRunError.swift
//  Hangar
//

/// What can go wrong when a program is run for what it prints.
nonisolated enum ProcessRunError: Error, Equatable {
    /// The program could not be started, ended by a signal nobody here sent, or what it
    /// printed could not be kept or read back.
    case failed(reason: String)

    /// The program did not end in time and was killed.
    case timedOut

    /// The task that ran the program was cancelled, and the program was killed.
    case cancelled

    /// The failure in words, for the log.
    var message: String {
        switch self {
        case .failed(let reason): reason
        case .timedOut: "It did not answer in time and was ended."
        case .cancelled: "Its answer was no longer needed, and it was ended."
        }
    }
}
