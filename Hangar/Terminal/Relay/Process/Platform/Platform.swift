//
//  Platform.swift
//  Hangar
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
/// - **A socket:** making one, an empty address, who is at the other end of a
///   connection, and writing to one whose reader is gone without a signal.
/// - **Naming a socket only if nothing has the name**, which keeps one of two sessions
///   started for the same path findable.
/// - **When a process started**, which tells it from a later one of the same number.
/// - **Starting a session's process** that inherits nothing from this one.
/// - **Where things are:** the folder of the sessions that are asked for by name, and
///   the user's temporary folder on macOS.
///
/// Beside it, `DescriptorWatch` says when a descriptor can be read or written, in a
/// form for each system.
nonisolated enum Platform {}
