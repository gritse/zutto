//
//  SessionSandbox+Processes.swift
//  HangarTests
//

import Darwin
import Foundation
@testable import Hangar

// What the sandbox asks of the system about processes, how it kills what a test left,
// and the sweep of what an earlier test process left behind.

extension SessionSandbox {
    /// How long a process has to be gone once it was killed.
    private static let endTimeout = Duration.seconds(5)

    /// How old a socket in the tests' folder has to be for the sweep to take it for
    /// one that a test process left behind: older than any test takes. A younger one
    /// may be the live session of a test process that runs beside this one.
    private static let leftBehindAfter: TimeInterval = 300

    /// Kills the processes that are still there and run the program they were noted
    /// with, and waits until they are gone.
    static func kill(_ processes: [pid_t: String]) async {
        for (pid, program) in processes where isRunning(pid, program: program) {
            Darwin.kill(pid, SIGKILL)
        }

        await waitUntil(timeout: endTimeout) {
            !processes.keys.contains(where: isAlive)
        }
    }

    /// Ends what an earlier test process left in the tests' folder, once for each
    /// test process: every socket there that is old enough is connected to, the
    /// session behind it killed, and the file removed.
    static let sweptOnce = Task { @MainActor in
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        var left: [pid_t: String] = [:]

        for name in names {
            let socket = folder + "/" + name

            guard SocketByHand.isSocket(at: socket), isOlder(socket, than: leftBehindAfter) else {
                continue
            }

            if let descriptor = try? SessionSocket.connect(to: socket) {
                if let peer = SessionSocket.peer(of: descriptor) {
                    left[peer.pid] = sessionProgram
                }

                close(descriptor)
            }

            unlink(socket)
        }

        await kill(left)
    }

    /// Whether the file at a path was made longer ago than this.
    private static func isOlder(_ path: String, than age: TimeInterval) -> Bool {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return false
        }

        return Date().timeIntervalSince1970 - TimeInterval(status.st_ctimespec.tv_sec) > age
    }

    nonisolated static func isAlive(_ pid: pid_t) -> Bool {
        Darwin.kill(pid, 0) == 0 || errno == EPERM
    }

    /// Whether the process of this id is there and runs the program of this name.
    nonisolated static func isRunning(_ pid: pid_t, program: String) -> Bool {
        guard isAlive(pid), let path = executablePath(of: pid) else {
            return false
        }

        return (path as NSString).lastPathComponent == program
    }

    /// The process's parent, or `nil` when the process is gone.
    nonisolated static func parent(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)

        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return nil
        }

        return pid_t(info.pbi_ppid)
    }

    private nonisolated static func executablePath(of pid: pid_t) -> String? {
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))

        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else {
            return nil
        }

        return String(cString: path)
    }
}
