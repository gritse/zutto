//
//  ProgramByHand.swift
//  ZuttoTests
//

import Foundation
import Synchronization
@testable import ZuttoRelay

/// A program a test starts with its signals as a new program has them, whatever this
/// process does with them, in a process group of its own: Foundation's `Process` on
/// Linux leaves a signal that this process ignores ignored in the program it starts,
/// and a test's process ignores `SIGTERM` once a signal stream watches it. It is this
/// process's child, and is waited for when a test asks whether it runs.
nonisolated final class ProgramByHand: Sendable {
    let processIdentifier: pid_t

    /// How it ended, as `waitpid(2)` says, once it was waited for.
    private let ending = Mutex<Int32?>(nil)

    /// Starts a program, its path first among its arguments, with the null device
    /// on its standard input and error, and on its output unless a descriptor of the
    /// test's is named for it.
    ///
    /// - Parameter environment: Variables it is started with, beside the usual few.
    init(_ executable: String, arguments: [String], environment: [String: String] = [:], output named: Int32? = nil) throws {
        let output = named ?? open("/dev/null", O_WRONLY | O_CLOEXEC)

        defer {
            if named == nil {
                close(output)
            }
        }

        let variables = ToolRun.usualEnvironment.merging(environment) { _, said in said }

        guard let pid = Platform.spawnForOutput(executable, arguments: arguments, environment: variables, output: output) else {
            throw CocoaError(.executableLoad)
        }

        processIdentifier = pid
    }

    /// Whether it has not ended yet.
    var isRunning: Bool {
        status == nil
    }

    /// What it exited with, or the signal that ended it, as `Process` says it; 0
    /// while it runs.
    var terminationStatus: Int32 {
        guard let status else {
            return 0
        }

        // The low seven bits are the signal that ended it, or 0 when it exited, and
        // its status is the byte above them (`WEXITSTATUS`, `WTERMSIG`).
        let signal = status & 0x7F

        return signal == 0 ? (status >> 8) & 0xFF : signal
    }

    /// How it ended, waited for now without blocking, or `nil` while it runs.
    private var status: Int32? {
        ending.withLock { ending in
            if ending == nil {
                var status: Int32 = 0

                if waitpid(processIdentifier, &status, WNOHANG) == processIdentifier {
                    ending = status
                }
            }

            return ending
        }
    }

    /// Ends it with `SIGTERM`.
    func terminate() {
        kill(processIdentifier, SIGTERM)
    }
}
