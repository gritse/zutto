//
//  SystemByHand.swift
//  HangarTests
//

import Foundation
@testable import Hangar

#if canImport(Darwin)
import Darwin
#endif

/// What a test asks each system in that system's own way: about a process and a file,
/// the calls whose names a test's helper has taken, and where the tests keep their
/// sockets. The session side's tests build for macOS and for Linux, and this is the one
/// place in them that knows which it is.
nonisolated enum SystemByHand {
    /// What `ioctl` is asked for the number of bytes that wait to be read:
    /// `FIONREAD`. The SDK makes it with a macro that Swift does not read,
    /// `_IOR('f', 127, int)`, so its value is written out, as SwiftTerm does
    /// (`Pty.swift` 175 at `6d86d9f`).
    static let bytesWaitingRequest: UInt = 0x4004_667F

    /// The folder the tests' sockets are in: `hangar-tests` in the user's temporary
    /// folder, beside the app's own `hangar` and `hangar-debug`.
    static let testsFolder = (Platform.userTemporaryFolder ?? NSTemporaryDirectory()) + "hangar-tests"

    /// How many descriptors `/bin/ls` lists in `/dev/fd` when it was started with
    /// the standard three and nothing else: those, and what it opens to read the
    /// folder, which is three more on macOS (seen on macOS 27.2).
    static let descriptorsLsHasOfItsOwn = 6

    /// Whether what watches a descriptor here leaves one behind that a program
    /// started meanwhile gets. `FileHandle` does on macOS: it watches a duplicate,
    /// made without close-on-exec, of the listening socket and of a window's
    /// connection. On Linux the session side watches the descriptor itself
    /// (`DescriptorWatch`).
    static let watchLeavesADescriptorToWhatIsStarted = true

    /// Makes a pipe with `pipe(2)`.
    @discardableResult
    static func pipe(_ descriptors: inout [Int32]) -> Int32 {
        Darwin.pipe(&descriptors)
    }

    /// Sends a signal with `kill(2)`.
    @discardableResult
    static func kill(_ pid: pid_t, _ signal: Int32) -> Int32 {
        Darwin.kill(pid, signal)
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
