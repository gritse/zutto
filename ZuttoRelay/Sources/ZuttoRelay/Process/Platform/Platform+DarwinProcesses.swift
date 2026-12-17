//
//  Platform+DarwinProcesses.swift
//  Zutto
//

#if canImport(Darwin)

import Darwin
import Dispatch
import Synchronization

// What `Platform` answers on macOS about the processes of the system: which there are,
// what each runs and was started with, where it is, and how long ago it started.
// Only processes of this user can be read: another's say nothing.

nonisolated extension Platform {
    // MARK: Which processes there are

    /// Every process of the system, or `nil` when the system cannot say: the list
    /// could not be read, or filled all the room it was given.
    static func processes() -> [pid_t]? {
        let needed = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)

        guard needed > 0 else {
            return nil
        }

        // Room for more than there were a moment before.
        var pids = [pid_t](repeating: 0, count: Int(needed) / MemoryLayout<pid_t>.size + 64)
        let size = Int32(pids.count * MemoryLayout<pid_t>.size)
        let filled = pids.withUnsafeMutableBytes { proc_listpids(UInt32(PROC_ALL_PIDS), 0, $0.baseAddress, size) }

        guard filled > 0, filled < size else {
            return nil
        }

        return pids.prefix(Int(filled) / MemoryLayout<pid_t>.size).filter { $0 > 0 }
    }

    /// Whether a process is gone, or ended and is not waited for yet (a zombie).
    static func hasEnded(_ pid: pid_t) -> Bool {
        guard let info = info(of: pid) else {
            return true
        }

        return info.pbi_status == SZOMB
    }

    // MARK: What a process is

    /// The path of the program a process runs, its full path, or `nil` when it
    /// cannot be read.
    static func executable(of pid: pid_t) -> String? {
        // PROC_PIDPATHINFO_MAXSIZE is 4 * MAXPATHLEN; Swift does not import that macro.
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))

        guard pid > 0, proc_pidpath(pid, &path, UInt32(path.count)) > 0 else {
            return nil
        }

        return String(cString: path)
    }

    /// Whether the file of the program a process runs is gone from its path: removed,
    /// or moved away, as an update does while the program runs.
    public static func programIsGone(of pid: pid_t) -> Bool {
        guard let path = executable(of: pid) else {
            return false
        }

        return access(path, F_OK) != 0
    }

    /// What the program a process runs can be started from once its file is gone:
    /// nothing on macOS, which keeps no file for it.
    public static func runningProgram(of pid: pid_t) -> String? {
        nil
    }

    /// What a process was started with, its program's name first, or `nil` when
    /// the system does not say: the process is gone, or not this user's.
    static func arguments(of pid: pid_t) -> [String]? {
        guard pid > 0, let bytes = startingWords(of: pid), bytes.count > MemoryLayout<Int32>.size else {
            return nil
        }

        // How many arguments there are, the program's path, the padding after it,
        // and then the arguments, each ended by a zero.
        let count = bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        var index = MemoryLayout<Int32>.size

        while index < bytes.count, bytes[index] != 0 {
            index += 1
        }

        while index < bytes.count, bytes[index] == 0 {
            index += 1
        }

        var arguments: [String] = []

        while arguments.count < count, index < bytes.count {
            let start = index

            while index < bytes.count, bytes[index] != 0 {
                index += 1
            }

            arguments.append(String(decoding: bytes[start..<index], as: UTF8.self))
            index += 1
        }

        return arguments
    }

    /// A process's environment, as it was started with it, or none when it cannot
    /// be read.
    static func environment(of pid: pid_t) -> [String: String] {
        guard pid > 0, let bytes = startingWords(of: pid) else {
            return [:]
        }

        return ProcessFacts.environment(inArguments: bytes[...])
    }

    /// What the system keeps of what a process was started with
    /// (`KERN_PROCARGS2`): the count of its arguments, its program's path, the
    /// arguments, and its environment.
    private static func startingWords(of pid: pid_t) -> [UInt8]? {
        var size = maximumArguments()
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var buffer = [UInt8](repeating: 0, count: size)

        guard size > 0, sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else {
            return nil
        }

        return Array(buffer.prefix(size))
    }

    /// The most a process's arguments and environment take up.
    private static func maximumArguments() -> Int {
        var mib: [Int32] = [CTL_KERN, KERN_ARGMAX]
        var maximum: Int32 = 0
        var size = MemoryLayout<Int32>.size

        guard sysctl(&mib, 2, &maximum, &size, nil, 0) == 0 else {
            return 0
        }

        return Int(maximum)
    }

    // MARK: Where a process is

    /// The parent of a process, or `nil` when it cannot be read.
    static func parent(of pid: pid_t) -> pid_t? {
        guard pid > 0, let info = info(of: pid) else {
            return nil
        }

        return pid_t(info.pbi_ppid)
    }

    /// The first child a process has, or `nil` for none.
    static func firstChild(of parent: pid_t) -> pid_t? {
        var children = [pid_t](repeating: 0, count: 16)
        let bytes = children.withUnsafeMutableBufferPointer { buffer in
            proc_listchildpids(parent, buffer.baseAddress, Int32(buffer.count * MemoryLayout<pid_t>.stride))
        }

        guard parent > 0, bytes > 0 else {
            return nil
        }

        return children.first { $0 > 0 }
    }

    /// A process's group, and the group that has the foreground of its terminal, or
    /// `nil` when they cannot be read. A process without a terminal has no
    /// foreground group: 0 or less.
    static func groups(of pid: pid_t) -> (group: pid_t, foreground: pid_t)? {
        guard pid > 0, let info = info(of: pid) else {
            return nil
        }

        return (pid_t(truncatingIfNeeded: info.pbi_pgid), pid_t(truncatingIfNeeded: info.e_tpgid))
    }

    /// The directory a process is in.
    static func currentDirectory(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)

        guard pid > 0, proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else {
            return nil
        }

        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }

        return path.hasPrefix("/") ? path : nil
    }

    private static func info(of pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)

        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return nil
        }

        return info
    }

    // MARK: When a process started

    /// Now, as the system counts a process's start (`ProcessBirth.moment`):
    /// microseconds since 1970.
    static func processClockNow() -> UInt64 {
        var time = timespec()

        clock_gettime(CLOCK_REALTIME, &time)

        return UInt64(time.tv_sec) * 1_000_000 + UInt64(time.tv_nsec / 1000)
    }

    /// How long a stretch of the count a process's start is in is.
    static func duration(ofProcessClock count: UInt64) -> Duration {
        .microseconds(count)
    }

    /// When a process that started at a moment of the system's count started by the
    /// wall clock, in microseconds since 1970: the same count here.
    public static func wallClockStart(of moment: UInt64) -> UInt64 {
        moment
    }

    // MARK: A process's end

    /// Watches a process for its end, through a dispatch source for the process on
    /// a queue, which says once when it exits, on that queue. A process that ended
    /// before the source watched it is not seen by the source: it is looked at once,
    /// and said to have ended, on the queue, when it is gone, another process has its
    /// number, or it ended and is not waited for yet, as on Linux.
    public static func watchEnd(of pid: pid_t, started: UInt64, on queue: DispatchQueue, then ended: @escaping @Sendable () -> Void) -> any ProcessEndWatching {
        let watch = ProcessSourceWatch(pid: pid, queue: queue, ended: ended)

        if birth(of: pid)?.moment != started || hasEnded(pid) {
            queue.async {
                watch.sayEnded()
            }
        }

        return watch
    }

    /// The watch for a process's end on macOS: a dispatch source for the process.
    private final class ProcessSourceWatch: ProcessEndWatching {
        private let source: any DispatchSourceProcess
        private let ended: @Sendable () -> Void

        /// Whether the end was said, or the watch cancelled: it says nothing more.
        private let isOver = Mutex(false)

        init(pid: pid_t, queue: DispatchQueue, ended: @escaping @Sendable () -> Void) {
            self.ended = ended
            source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: queue)
            source.setEventHandler { [weak self] in
                self?.sayEnded()
            }
            source.resume()
        }

        /// The source says the end at once: a hint changes nothing.
        func hint() {}

        func cancel() {
            isOver.withLock { $0 = true }
            source.cancel()
        }

        /// Says the end, once.
        func sayEnded() {
            let wasOver = isOver.withLock { isOver in
                defer {
                    isOver = true
                }

                return isOver
            }

            guard !wasOver else {
                return
            }

            source.cancel()
            ended()
        }
    }
}

#endif
