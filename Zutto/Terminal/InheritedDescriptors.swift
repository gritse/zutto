//
//  InheritedDescriptors.swift
//  Zutto
//

import Darwin
import ZuttoRelay

/// What the app has open that a shell its own view starts would get.
///
/// SwiftTerm starts that shell with `forkpty` and `execve`, so the shell gets every
/// descriptor of the app that is not closed on exec. The app's own are (the
/// transport's, the socket's, `SessionPipes`), but not every framework's: Metal
/// keeps its shader caches open without it once a view has drawn, and the second
/// tab's shell held them (#102).
nonisolated enum InheritedDescriptors {
    /// Marks every descriptor of the app above the standard three to be closed
    /// when a program is started. Called on the main actor right before the view
    /// starts its shell: a file a framework opens on another thread in between
    /// still reaches it.
    static func closeAllOnExec() {
        for descriptor in open() where descriptor > STDERR_FILENO {
            DescriptorFlags.setCloseOnExec(descriptor)
        }
    }

    /// The app's open descriptors, as the system lists them, or none when it does
    /// not.
    static func open() -> [Int32] {
        let pid = getpid()
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)

        guard needed > 0 else {
            return []
        }

        let stride = MemoryLayout<proc_fdinfo>.stride

        // Room for a few more, opened since it was asked.
        var infos = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 16)

        let filled = infos.withUnsafeMutableBytes { buffer in
            proc_pidinfo(pid, PROC_PIDLISTFDS, 0, buffer.baseAddress, Int32(buffer.count))
        }

        guard filled > 0 else {
            return []
        }

        return infos.prefix(Int(filled) / stride).map(\.proc_fd)
    }
}
