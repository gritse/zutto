//
//  SystemByHand+Darwin.swift
//  ZuttoTests
//

#if canImport(Darwin)

import Darwin
import Foundation
@testable import ZuttoRelay

// What a test asks macOS in its own way.

extension SystemByHand {
    /// Makes a pipe with `pipe(2)`. macOS cannot make its ends closed when a program
    /// is started in the same step: whoever asks sets that.
    @discardableResult
    static func pipe(_ descriptors: inout [Int32]) -> Int32 {
        Darwin.pipe(&descriptors)
    }

    /// Makes two connected sockets with `socketpair(2)`.
    @discardableResult
    static func socketPair(_ descriptors: inout [Int32]) -> Int32 {
        socketpair(AF_UNIX, SOCK_STREAM, 0, &descriptors)
    }

    /// Whether a process has ended and still has its number, because nobody asked
    /// about its end. macOS tells nothing of such a process, and the tests' sessions
    /// are asked about at once there.
    static func hasEnded(_ pid: pid_t) -> Bool {
        false
    }

    /// How much memory of its own this process has, in bytes, what was compressed
    /// or swapped out too, or `nil` when the system does not say.
    static func memoryInUse() -> Int? {
        var usage = rusage_info_v4()

        let status = withUnsafeMutablePointer(to: &usage) { usage in
            usage.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
            }
        }

        return status == 0 ? Int(usage.ri_phys_footprint) : nil
    }

    /// The name the system shows for a process (`ps`, `top`), or `nil` when it
    /// does not say.
    static func processName(of pid: pid_t) -> String? {
        var name = [CChar](repeating: 0, count: 64)

        guard proc_name(pid, &name, UInt32(name.count)) > 0 else {
            return nil
        }

        return String(cString: name)
    }

    /// How many bytes a socket's path may have.
    static let longestSocketPath = 103

    /// What `ioctl` is asked for the number of bytes that wait to be read:
    /// `FIONREAD`. The SDK makes it with a macro that Swift does not read,
    /// `_IOR('f', 127, int)`, so its value is written out, as SwiftTerm does
    /// (`Pty.swift` 175 at `6d86d9f`).
    static let bytesWaitingRequest: UInt = 0x4004_667F

    /// Whether the system says where a program runs from once its file was removed:
    /// macOS does not.
    static let saysTheProgramOfARemovedFile = false

    /// Whether the agent's program under test is the tool, `zutto-session`: not on
    /// macOS, where it is Zutto Agent's (`SessionProgram.agentUnderTest`).
    static let agentProgramIsTheTool = false

    /// The folder the tests' sockets are in: `zutto-tests` in the user's temporary
    /// folder, beside the app's own `zutto` and `zutto-debug`.
    static let testsFolder = (Platform.userTemporaryFolder ?? NSTemporaryDirectory()) + "zutto-tests"

    /// What connecting to a socket fails with when as many connections wait to be
    /// accepted as may: macOS refuses, as it refuses a socket nobody listens on.
    static let errorOfAFullQueue = SessionSocketError.noSession(errno: ECONNREFUSED)

    /// How many descriptors `/bin/ls` lists in `/dev/fd` when it was started with
    /// the standard three and nothing else: those, and what it opens to read the
    /// folder, which is three more on macOS (seen on macOS 27.2).
    static let descriptorsLsHasOfItsOwn = 6

    /// Whether a test's own process may start a session: starting one marks no
    /// descriptor of the process that starts it.
    static let startingASessionLeavesDescriptorsAsTheyAre = true

    /// Whether writing to a socket with nobody reading at its other end leaves
    /// this process alone. On macOS that is set on each socket.
    static func isSafeFromSIGPIPE(_ descriptor: Int32) -> Bool {
        Platform.raisesNoSIGPIPE(descriptor)
    }

    /// The process's parent, or `nil` when the process is gone.
    static func parent(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)

        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return nil
        }

        return pid_t(info.pbi_ppid)
    }

    /// Where the program is that the process runs, or `nil` when the system does
    /// not say.
    static func executablePath(of pid: pid_t) -> String? {
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))

        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else {
            return nil
        }

        return String(cString: path)
    }

    /// The process that answers for a process to macOS's privacy, or `nil` when the
    /// system does not say: itself, or the app it was started from, however many
    /// steps back: a launch agent is its own. The system's call for it is not in
    /// the SDK, and is looked up by name.
    static func responsible(of pid: pid_t) -> pid_t? {
        typealias Responsible = @convention(c) (pid_t) -> pid_t

        // `RTLD_DEFAULT`, which the SDK makes with a macro Swift does not read.
        let everyImage = UnsafeMutableRawPointer(bitPattern: -2)

        guard let symbol = dlsym(everyImage, "responsibility_get_pid_responsible_for_pid") else {
            return nil
        }

        let responsible = unsafeBitCast(symbol, to: Responsible.self)(pid)

        return responsible > 0 ? responsible : nil
    }

    /// When the file at a path last changed, in seconds since 1970, or `nil` when
    /// nothing is there. For a socket nobody touched, that is when it was made.
    static func changeTime(of path: String) -> TimeInterval? {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return nil
        }

        return TimeInterval(status.st_ctimespec.tv_sec)
    }
}

#endif
