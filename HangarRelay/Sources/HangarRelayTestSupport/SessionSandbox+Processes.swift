//
//  SessionSandbox+Processes.swift
//  HangarTests
//

import Foundation
@testable import HangarRelay

// What the sandbox asks of the system about processes, how it kills what a test left,
// and the sweep of what an earlier test process left behind.

extension SessionSandbox {
    /// How long a process has to be gone once it was killed.
    private static let endTimeout = Duration.seconds(5)

    /// How old a socket in the tests' folder has to be for the sweep to take it for
    /// one that a test process left behind: older than any test takes. A younger one
    /// may be the live session of a test process that runs beside this one.
    private static let leftBehindAfter: TimeInterval = 300

    /// Kills the processes that are still there and run a program they were noted
    /// with, and waits until they are gone. This process is never among them: a
    /// test that listens on a socket of the sandbox's itself is what the socket
    /// leads to.
    static func kill(_ processes: [pid_t: Set<String>]) async {
        let others = processes.filter { $0.key != getpid() }

        for (pid, programs) in others where isRunning(pid, oneOf: programs) {
            SystemByHand.kill(pid, SIGKILL)
        }

        await waitUntil(timeout: endTimeout) {
            !others.keys.contains(where: isAlive)
        }
    }

    /// Ends what an earlier test process left in the tests' folder, once for each
    /// test process: every socket there that is old enough is connected to, the
    /// session behind it killed, and the file removed.
    static let sweptOnce = Task { @MainActor in
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        var left: [pid_t: Set<String>] = [:]

        for name in names {
            let socket = folder + "/" + name

            guard SocketByHand.isSocket(at: socket), isOlder(socket, than: leftBehindAfter) else {
                continue
            }

            if let descriptor = try? SessionSocket.connect(to: socket) {
                if let peer = SessionSocket.peer(of: descriptor) {
                    left[peer.pid] = sessionPrograms
                }

                close(descriptor)
            }

            unlink(socket)
        }

        await kill(left)
    }

    /// Whether the file at a path was made longer ago than this.
    private static func isOlder(_ path: String, than age: TimeInterval) -> Bool {
        guard let changed = SystemByHand.changeTime(of: path) else {
            return false
        }

        return Date().timeIntervalSince1970 - changed > age
    }

    nonisolated static func isAlive(_ pid: pid_t) -> Bool {
        SystemByHand.isAlive(pid)
    }

    /// Whether the process of this id is there and runs a program of one of these
    /// names.
    nonisolated static func isRunning(_ pid: pid_t, oneOf programs: Set<String>) -> Bool {
        guard isAlive(pid), let path = SystemByHand.executablePath(of: pid) else {
            return false
        }

        guard let name = path.split(separator: "/").last else {
            return false
        }

        return programs.contains(String(name))
    }

    /// The process's parent, or `nil` when the process is gone.
    nonisolated static func parent(of pid: pid_t) -> pid_t? {
        SystemByHand.parent(of: pid)
    }
}
