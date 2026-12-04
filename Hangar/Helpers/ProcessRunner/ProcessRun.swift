//
//  ProcessRun.swift
//  Hangar
//

import Foundation

/// How a program that was run to its end did: what it exited with, and what it printed.
nonisolated struct ProcessRun: Equatable, Sendable {
    /// The status the program exited with.
    let status: Int32

    /// What it printed to standard output.
    let output: Data

    /// What it printed to standard error.
    let errors: Data
}
