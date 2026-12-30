//
//  FakeSSH.swift
//  Zutto
//

import Foundation

/// Stands in for `ssh` in tests: it starts nothing, records the argument lists it was
/// handed, and answers what the test tells it to.
final class FakeSSH: SSHRunning {
    /// One thing the fake was asked.
    enum Call: Equatable {
        case run([String])
        case runReading([String], input: Data)
        case bridge([String])
        case spawn([String])
        case kill(Int32)
    }

    /// Everything the fake was asked, in order.
    private(set) var calls: [Call] = []

    /// What `ssh` exits with when it is run to its end, by its argument list. Without
    /// one, it exits with success and prints nothing.
    var answer: ([String]) -> ProcessRun = { _ in ProcessRun(status: 0, output: Data(), errors: Data()) }

    /// When set, `ssh` cannot be run to its end, for this reason.
    var runFailure: ProcessRunError?

    /// Why `ssh` cannot be run to its end with an argument list, or `nil` when it can.
    var failure: ([String]) -> ProcessRunError? = { _ in nil }

    /// How long each `ssh` that was run to its end had, in order.
    private(set) var timeouts: [Duration] = []

    /// Awaited before a run answers, so that a test can have several wait at once.
    var beforeAnswering: () async -> Void = {}

    /// Why no `ssh` with pipes can be started: the fake has no program to start.
    var bridgeFailure = SessionLaunchError.spawn(reason: "FakeSSH starts no program")

    /// The argument lists `ssh` was run to its end with, in order.
    var runs: [[String]] {
        calls.compactMap { call in
            guard case .run(let arguments) = call else {
                return nil
            }

            return arguments
        }
    }

    /// The argument lists `ssh` was started with and not waited for, in order.
    var spawns: [[String]] {
        calls.compactMap { call in
            guard case .spawn(let arguments) = call else {
                return nil
            }

            return arguments
        }
    }

    func run(_ arguments: [String], timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        calls.append(.run(arguments))
        timeouts.append(timeout)

        await beforeAnswering()

        if let failure = runFailure ?? failure(arguments) {
            throw failure
        }

        return answer(arguments)
    }

    func run(_ arguments: [String], input: Data, timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        calls.append(.runReading(arguments, input: input))

        await beforeAnswering()

        if let runFailure {
            throw runFailure
        }

        return answer(arguments)
    }

    func bridge(_ arguments: [String]) throws(SessionLaunchError) -> SessionChild {
        calls.append(.bridge(arguments))

        throw bridgeFailure
    }

    func spawn(_ arguments: [String]) {
        calls.append(.spawn(arguments))
    }

    func kill(_ pid: Int32) {
        calls.append(.kill(pid))
    }
}
