//
//  FakeShell.swift
//  HangarTests
//

import Synchronization
@testable import HangarRelay

/// Stands in for a tab's shell on the session side: it starts no process, records what
/// it is told, and is to the system what the test says it is. What a shell would print
/// is put into the session's inbox by the test.
nonisolated final class FakeShell: ShellRunning {
    /// One thing the fake was told.
    enum Call: Equatable, Sendable {
        case start(executable: String, environment: [String], name: String, directory: String)
        case write([UInt8])
        case resize(TerminalSize)
        case end
    }

    private let told = Mutex<[Call]>([])
    private let current: Mutex<ShellProcesses?>

    /// - Parameter processes: What the shell is to the system from the start.
    init(processes: ShellProcesses? = nil) {
        current = Mutex(processes)
    }

    /// Everything the fake was told, in order. Being asked for `processes` is not
    /// among it.
    var calls: [Call] {
        told.withLock { $0 }
    }

    var processes: ShellProcesses? {
        current.withLock { $0 }
    }

    /// The shell is this to the system from now on: `nil` for one that does not run.
    func become(_ processes: ShellProcesses?) {
        current.withLock { $0 = processes }
    }

    func start(executable: String, environment: [String], name: String, directory: String) {
        record(.start(executable: executable, environment: environment, name: name, directory: directory))
    }

    func write(_ bytes: ArraySlice<UInt8>) {
        record(.write(Array(bytes)))
    }

    func resize(to size: TerminalSize) {
        record(.resize(size))
    }

    func end() {
        record(.end)
    }

    private func record(_ call: Call) {
        told.withLock { $0.append(call) }
    }
}
