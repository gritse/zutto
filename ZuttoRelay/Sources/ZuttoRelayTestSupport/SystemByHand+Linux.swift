//
//  SystemByHand+Linux.swift
//  ZuttoTests
//

#if os(Linux)

import Foundation
@testable import ZuttoRelay

// What a test asks Linux in its own way.

extension SystemByHand {
    /// Makes a pipe whose ends are closed when a program is started, in one step
    /// (`pipe2`): another test may start one at any moment.
    @discardableResult
    static func pipe(_ descriptors: inout [Int32]) -> Int32 {
        pipe2(&descriptors, O_CLOEXEC)
    }

    /// Makes two connected sockets that are closed when a program is started, in
    /// one step.
    @discardableResult
    static func socketPair(_ descriptors: inout [Int32]) -> Int32 {
        socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, &descriptors)
    }

    /// How many bytes a socket's path may have.
    static let longestSocketPath = 107

    /// What `ioctl` is asked for the number of bytes that wait to be read.
    static let bytesWaitingRequest = UInt(FIONREAD)

    /// Whether the system says where a program runs from once its file was removed:
    /// Linux says the path it had.
    static let saysTheProgramOfARemovedFile = true

    /// Whether the agent's program under test is the tool, `zutto-session`: on
    /// Linux, which has no Zutto Agent (`SessionProgram.agentUnderTest`).
    static let agentProgramIsTheTool = true

    /// The folder the tests' sockets are in: one of this user's under `/tmp`,
    /// beside the one of the sessions that are asked for by name.
    static let testsFolder = "/tmp/zutto-tests-\(getuid())"

    /// What connecting to a socket fails with when as many connections wait to be
    /// accepted as may: Linux would have the connection wait, and is asked not to.
    static let errorOfAFullQueue = SessionSocketError.noAnswer

    /// How many descriptors `/bin/ls` lists in `/dev/fd` when it was started with
    /// the standard three and nothing else: those, and the folder it reads.
    static let descriptorsLsHasOfItsOwn = 4

    /// Whether a test's own process may start a session: on Linux starting one marks
    /// every descriptor of the process that starts it, to be closed when it starts
    /// a program.
    static let startingASessionLeavesDescriptorsAsTheyAre = false

    /// Whether writing to a socket with nobody reading at its other end leaves
    /// this process alone. Linux has nothing to set on a socket for it: the
    /// process ignores the signal, which the transport sees to.
    static func isSafeFromSIGPIPE(_ descriptor: Int32) -> Bool {
        true
    }

    /// The process that answers for a process to the system's privacy: nobody on
    /// Linux, which has no such thing.
    static func responsible(of pid: pid_t) -> pid_t? {
        nil
    }

    /// The process's parent, or `nil` when the process is gone: the fourth field
    /// of the system's record of it, counted from behind the program's name, which
    /// may hold spaces.
    static func parent(of pid: pid_t) -> pid_t? {
        guard let record = FileManager.default.contents(atPath: "/proc/\(pid)/stat") else {
            return nil
        }

        let text = String(decoding: record, as: UTF8.self)

        guard let nameEnd = text.lastIndex(of: ")") else {
            return nil
        }

        let fields = text[text.index(after: nameEnd)...].split(separator: " ")

        guard fields.count > 1 else {
            return nil
        }

        return pid_t(fields[1])
    }

    /// Whether a process has ended and still has its number, because nobody asked
    /// about its end: state `Z` in the system's record of it. Whatever adopts a
    /// session, the first process or one nearer that said it would, may take its
    /// time to ask, or never do.
    static func hasEnded(_ pid: pid_t) -> Bool {
        guard let record = FileManager.default.contents(atPath: "/proc/\(pid)/stat") else {
            return false
        }

        let text = String(decoding: record, as: UTF8.self)

        guard let nameEnd = text.lastIndex(of: ")") else {
            return false
        }

        return text[text.index(after: nameEnd)...].split(separator: " ").first == "Z"
    }

    /// How much memory of its own this process has, in bytes, what was swapped out
    /// too, or `nil` when the system does not say.
    static func memoryInUse() -> Int? {
        guard let status = FileManager.default.contents(atPath: "/proc/self/status") else {
            return nil
        }

        let kilobytes = String(decoding: status, as: UTF8.self)
            .split(separator: "\n")
            .filter { $0.hasPrefix("RssAnon:") || $0.hasPrefix("VmSwap:") }
            .compactMap { $0.split(whereSeparator: \.isWhitespace).dropFirst().first.flatMap { Int($0) } }

        return kilobytes.isEmpty ? nil : kilobytes.reduce(0, +) * 1024
    }

    /// The name the system shows for a process (`ps`, `top`, `pgrep`): its record's
    /// `comm`, or `nil` when it does not say.
    static func processName(of pid: pid_t) -> String? {
        FileManager.default.contents(atPath: "/proc/\(pid)/comm").map {
            String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .newlines)
        }
    }

    /// Where the program is that the process runs, or `nil` when the system does
    /// not say.
    static func executablePath(of pid: pid_t) -> String? {
        try? FileManager.default.destinationOfSymbolicLink(atPath: "/proc/\(pid)/exe")
    }

    /// When the file at a path last changed, in seconds since 1970, or `nil` when
    /// nothing is there. For a socket nobody touched, that is when it was made.
    static func changeTime(of path: String) -> TimeInterval? {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return nil
        }

        return TimeInterval(status.st_ctim.tv_sec)
    }
}

#endif
