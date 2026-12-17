//
//  Platform+LinuxProcesses.swift
//  Zutto
//

#if os(Linux)

import Dispatch
import Foundation

// What `Platform` answers on Linux about the processes of the system, from what the
// system keeps of each under `/proc/<pid>/`: which there are, what each runs and was
// started with, where it is, and how long ago it started. Only processes of this
// user can be read: another's say nothing.

nonisolated extension Platform {
    // MARK: Which processes there are

    /// Every process of the system, or `nil` when the system cannot say: `/proc`
    /// cannot be read.
    static func processes() -> [pid_t]? {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: "/proc") else {
            return nil
        }

        return names.compactMap { pid_t($0) }.filter { $0 > 0 }
    }

    /// Whether a process is gone, or ended and is not waited for yet (a zombie, or
    /// one being taken away). One whose record the system could not read now, for
    /// want of a descriptor or of memory, has not ended.
    static func hasEnded(_ pid: pid_t) -> Bool {
        switch readRecord(of: pid) {
        case .gone:
            return true

        case .unreadable:
            return false

        case .fields(let fields):
            return isEnded(fields)
        }
    }

    /// Whether the process that started at a moment has ended: it is gone, another
    /// process has its number, or it ended and is not waited for yet. One whose
    /// record the system could not read now has not ended.
    static func hasEnded(_ pid: pid_t, startedAt started: UInt64) -> Bool {
        switch readRecord(of: pid) {
        case .gone:
            return true

        case .unreadable:
            return false

        case .fields(let fields):
            return start(in: fields) != started || isEnded(fields)
        }
    }

    /// Whether a record's state is that of a process that ended: a zombie, or one
    /// being taken away.
    private static func isEnded(_ fields: [Substring]) -> Bool {
        let state = fields.first?.first

        return state == "Z" || state == "X"
    }

    // MARK: What a process is

    /// The path of the program a process runs, or `nil` when it cannot be read. A
    /// program whose file was replaced or removed while it runs is said at the path
    /// it had: the system adds ` (deleted)` to it, which is left out.
    static func executable(of pid: pid_t) -> String? {
        guard pid > 0, let path = link("/proc/\(pid)/exe") else {
            return nil
        }

        return path.hasSuffix(deletedMark) ? String(path.dropLast(deletedMark.count)) : path
    }

    /// What the system adds to the path of a file that is gone, where it says
    /// where a process's program or directory is.
    private static let deletedMark = " (deleted)"

    /// Whether the file of the program a process runs is gone from its path: removed,
    /// or replaced by another, as an update does while the program runs.
    public static func programIsGone(of pid: pid_t) -> Bool {
        pid > 0 && link("/proc/\(pid)/exe")?.hasSuffix(deletedMark) == true
    }

    /// What the program a process runs can be started from, also once its file is
    /// gone: the file the system keeps for the process while it runs. It is the
    /// version the process runs, which the file at its path may no longer be.
    public static func runningProgram(of pid: pid_t) -> String? {
        pid > 0 ? "/proc/\(pid)/exe" : nil
    }

    /// What a process was started with, its program's name first, or `nil` when
    /// the system does not say: the process is gone, ended, or not this user's.
    static func arguments(of pid: pid_t) -> [String]? {
        guard pid > 0, let bytes = contents("/proc/\(pid)/cmdline"), !bytes.isEmpty else {
            return nil
        }

        // Each argument is ended by a zero.
        return bytes.split(separator: 0, omittingEmptySubsequences: false).dropLast().map { String(decoding: $0, as: UTF8.self) }
    }

    /// A process's environment, as it was started with it, or none when it cannot
    /// be read.
    static func environment(of pid: pid_t) -> [String: String] {
        guard pid > 0, let bytes = contents("/proc/\(pid)/environ") else {
            return [:]
        }

        var variables: [String: String] = [:]

        for entry in bytes.split(separator: 0) {
            let text = String(decoding: entry, as: UTF8.self)

            guard let separator = text.firstIndex(of: "=") else {
                continue
            }

            variables[String(text[..<separator])] = String(text[text.index(after: separator)...])
        }

        return variables
    }

    // MARK: Where a process is

    /// The parent of a process, or `nil` when it cannot be read.
    static func parent(of pid: pid_t) -> pid_t? {
        guard pid > 0, let fields = record(of: pid), fields.count > parentField else {
            return nil
        }

        return pid_t(fields[parentField])
    }

    /// The first child a process has, or `nil` for none.
    ///
    /// The system lists the children of each of a process's threads apart
    /// (`/proc/<pid>/task/<tid>/children`), and a child is listed under the thread
    /// that started it, which need not be the first: every thread's list is read.
    /// Where the system keeps no such lists, every process is asked for its parent.
    static func firstChild(of parent: pid_t) -> pid_t? {
        guard parent > 0 else {
            return nil
        }

        let tasks = "/proc/\(parent)/task"

        if let threads = try? FileManager.default.contentsOfDirectory(atPath: tasks),
           FileManager.default.fileExists(atPath: tasks + "/\(parent)/children") {
            let children = threads.flatMap { thread in
                String(decoding: contents(tasks + "/" + thread + "/children") ?? [], as: UTF8.self)
                    .split(separator: " ")
                    .compactMap { pid_t($0) }
            }

            return children.min()
        }

        return processes()?.filter { self.parent(of: $0) == parent }.min()
    }

    /// A process's group, and the group that has the foreground of its terminal, or
    /// `nil` when they cannot be read. A process without a terminal has no
    /// foreground group: 0 or less.
    static func groups(of pid: pid_t) -> (group: pid_t, foreground: pid_t)? {
        guard pid > 0, let fields = record(of: pid), fields.count > foregroundField,
              let group = pid_t(fields[groupField]), let foreground = pid_t(fields[foregroundField])
        else {
            return nil
        }

        return (group, foreground)
    }

    /// The directory a process is in, or `nil` when it cannot be read or is gone.
    static func currentDirectory(of pid: pid_t) -> String? {
        guard pid > 0, let path = link("/proc/\(pid)/cwd"), path.hasPrefix("/"), !path.hasSuffix(deletedMark) else {
            return nil
        }

        return path
    }

    // MARK: This program

    /// Where this program's file is, or `nil` when the system does not say: where it
    /// was when the program started, also when it was replaced or removed since.
    public static var thisProgram: String? {
        executable(of: getpid())
    }

    /// What a second process of this program is started from: the file this process
    /// runs, as the system keeps it while it runs, so that the second runs the same
    /// program after an update replaced the file at its path.
    public static let programToStart: String? = "/proc/self/exe"

    /// Gives this process a name the system shows for it (`ps`, `top`, `pgrep`),
    /// its first 15 bytes. A program started from a file of another name, as
    /// `/proc/self/exe`, is otherwise shown by that one, `exe`.
    ///
    /// It is what `prctl(PR_SET_NAME)` sets, written to the process's own record
    /// (`/proc/self/comm`, the main thread's, which any thread of the process may
    /// write): `prctl` takes its arguments as C's variadic functions do, which Swift
    /// cannot call. One that cannot be written leaves the name as it was.
    public static func nameThisProcess(_ name: String) {
        let descriptor = open("/proc/self/comm", O_WRONLY | O_CLOEXEC)

        guard descriptor >= 0 else {
            return
        }

        let bytes = Array(name.utf8.prefix(15))

        _ = bytes.withUnsafeBytes { Platform.write(descriptor, $0.baseAddress, $0.count) }
        _ = Platform.close(descriptor)
    }

    // MARK: When a process started

    /// Now, as the system counts a process's start (`ProcessBirth.moment`): clock
    /// ticks since the system started.
    ///
    /// The time since the system started is asked of the clock that counts it,
    /// sleep included, as the kernel counts a process's start (`CLOCK_BOOTTIME`):
    /// `/proc/uptime` is a container's own in some containers, where a process's
    /// start is still counted from the host's start.
    static func processClockNow() -> UInt64 {
        var time = timespec()

        clock_gettime(CLOCK_BOOTTIME, &time)

        return UInt64(time.tv_sec) * ticksPerSecond + UInt64(time.tv_nsec) * ticksPerSecond / 1_000_000_000
    }

    /// How long a stretch of the count a process's start is in is.
    static func duration(ofProcessClock count: UInt64) -> Duration {
        .milliseconds(count * 1000 / ticksPerSecond)
    }

    /// When a process that started at a moment of the system's count started by the
    /// wall clock, in microseconds since 1970: now, less how long ago it started.
    public static func wallClockStart(of moment: UInt64) -> UInt64 {
        let now = processClockNow()
        let age = (now > moment ? now - moment : 0) * 1_000_000 / ticksPerSecond
        var time = timespec()

        clock_gettime(CLOCK_REALTIME, &time)

        let wall = UInt64(time.tv_sec) * 1_000_000 + UInt64(time.tv_nsec / 1000)

        return wall > age ? wall - age : 0
    }

    /// How many clock ticks a second has, as a process's start is counted.
    private static let ticksPerSecond = UInt64(max(sysconf(Int32(_SC_CLK_TCK)), 1))

    // MARK: A process's end

    /// Watches a process for its end. Linux has no dispatch source for a process: it
    /// is looked at (`ProcessEndLook`), at once and then every so often, and ended
    /// when it is gone, another process has its number, or it ended and is not
    /// waited for yet.
    public static func watchEnd(of pid: pid_t, started: UInt64, on queue: DispatchQueue, then ended: @escaping @Sendable () -> Void) -> any ProcessEndWatching {
        ProcessEndLook(on: queue, isGone: { hasEnded(pid, startedAt: started) }, then: ended)
    }

    // MARK: What the system keeps of a process

    /// What reading a process's record came to.
    enum RecordRead {
        /// Its fields after its program's name, its state first.
        case fields([Substring])

        /// There is no process of the number: the system has no record of it
        /// (`ENOENT`, or `ESRCH` for one that went while it was read).
        case gone

        /// The system could not read it now (`EMFILE`, `ENOMEM`, …), or what it
        /// read cannot be told: that says nothing of the process.
        case unreadable
    }

    /// Reads a process's record (`/proc/<pid>/stat`): the fields after its
    /// program's name, its state first. The name is in brackets and may hold
    /// spaces and brackets itself, so the fields are counted from behind its last
    /// bracket.
    static func readRecord(of pid: pid_t) -> RecordRead {
        guard pid > 0 else {
            return .gone
        }

        let descriptor = open("/proc/\(pid)/stat", O_RDONLY | O_CLOEXEC)

        guard descriptor >= 0 else {
            return errno == ENOENT || errno == ESRCH ? .gone : .unreadable
        }

        defer {
            _ = Platform.close(descriptor)
        }

        var bytes = [UInt8](repeating: 0, count: 4096)
        var count = 0

        while count < bytes.count {
            let read = bytes.withUnsafeMutableBytes { buffer in
                Platform.read(descriptor, buffer.baseAddress.map { $0 + count }, buffer.count - count)
            }

            if read > 0 {
                count += read
            } else if read == 0 {
                break
            } else if errno != EINTR {
                return errno == ESRCH || errno == ENOENT ? .gone : .unreadable
            }
        }

        let text = String(decoding: bytes[..<count], as: UTF8.self)

        guard let nameEnd = text.lastIndex(of: ")") else {
            return .unreadable
        }

        return .fields(text[text.index(after: nameEnd)...].split(separator: " "))
    }

    /// The fields of a process's record after its program's name, its state first,
    /// or `nil` when it cannot be read.
    private static func record(of pid: pid_t) -> [Substring]? {
        guard case .fields(let fields) = readRecord(of: pid) else {
            return nil
        }

        return fields
    }

    /// When a process started, from its record's fields: clock ticks since the
    /// system started, the 22nd field of all, with the process id and the name
    /// before the first of these.
    static func start(in fields: [Substring]) -> UInt64? {
        let startField = 22 - 3

        return fields.count > startField ? UInt64(fields[startField]) : nil
    }

    /// Where the parent, the group and the terminal's foreground group are among the
    /// fields behind the name: the 4th, 5th and 8th of all, with the process id and
    /// the name before the first of these.
    private static let parentField = 4 - 3
    private static let groupField = 5 - 3
    private static let foregroundField = 8 - 3

    private static func contents(_ path: String) -> [UInt8]? {
        FileManager.default.contents(atPath: path).map { [UInt8]($0) }
    }

    private static func link(_ path: String) -> String? {
        try? FileManager.default.destinationOfSymbolicLink(atPath: path)
    }
}

#endif
