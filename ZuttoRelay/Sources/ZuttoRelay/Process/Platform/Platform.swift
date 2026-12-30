//
//  Platform.swift
//  Zutto
//

/// What macOS and Linux do differently, asked in one place. The session side builds
/// for both, and the rest of it does not know which system it is on: each system has
/// its answers in a file of its own beside this one, and nothing outside this folder
/// names a system or its C library.
///
/// What it answers:
///
/// - **The system's calls whose names a type here has taken:** `read`, `write`,
///   `close`, `accept`, `connect`, `bind` and `listen`. Inside a type that has a
///   `close()` of its own the plain name means that one, so the call is asked for
///   here.
/// - **A pipe** no program gets that is started meanwhile.
/// - **A socket:** making one, an empty address, who is at the other end of a
///   connection, whether something listens at a path, and writing to one whose
///   reader is gone without a signal.
/// - **Naming a socket only if nothing has the name**, which keeps one of two sessions
///   started for the same path findable.
/// - **When a process started**, which tells it from a later one of the same number,
///   as the system counts it, how long ago that is, and when by the wall clock.
/// - **The moment by the wall clock**, in milliseconds since 1970
///   (`wallClockMilliseconds`), the same call on both systems.
/// - **The processes of the system:** which there are, what program each runs and
///   what it was started with, whether one ended, a zombie too (only a process the
///   system has no record of is gone: one whose record it cannot read now has not
///   ended), whether the file of its program is gone and what the program can still
///   be started from then, its parent, first child, groups, directory and
///   environment.
/// - **The watch for a process's end** (`watchEnd`), which says it once, also for a
///   process that ended before it was watched or whose number another has now.
/// - **This program:** its file, what a second process of it is started from, which
///   is the file it runs on Linux (`/proc/self/exe`), and the name the system shows
///   for a process started from a file of another name (`nameThisProcess`).
/// - **Starting a session's process** that inherits nothing from this one, whether
///   it answers to an app for the system's privacy, and what one a daemon started
///   closes of what it inherited all the same (`closeInherited`).
/// - **Starting a short program for its output** (`spawnForOutput`), in a group of
///   its own, with nothing of this process's but the pipe it prints to, and the one it
///   reads from when it is handed something.
/// - **Where the certificates of authorities are** (`certificateFiles`), by which a
///   server is known.
/// - **A file:** its flush to the disk, and when it last changed.
/// - **The system's log** (`systemLog`).
/// - **The bash that comes with the system**, where it is too old for the shell
///   integration (`outdatedBash`).
/// - **Where things are:** the folder of the sessions that are asked for by name, the
///   user's temporary folder on macOS, and what keeps the system's cleaner of
///   temporary files from a session's folder on Linux.
///
/// Each file's extension is `nonisolated` itself: an extension does not take that
/// from the type it extends, and what is declared in one would belong to the main
/// actor, as everything does that says nothing else.
public nonisolated enum Platform {}
