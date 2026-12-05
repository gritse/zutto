//
//  ProcessBirth.swift
//  Hangar
//

import Foundation

/// Whose a process is and when it started, as the system has it (`Platform.birth`).
/// A process id alone names whatever has the number now. With the moment it started,
/// it names one process: no other has both.
nonisolated struct ProcessBirth: Equatable, Sendable {
    /// The user the process runs as.
    let uid: uid_t

    /// When the process started, in the system's own count: microseconds since 1970
    /// on macOS, clock ticks since the system started on Linux. Two of them are only
    /// compared, and only on the system that gave them.
    let moment: UInt64
}
