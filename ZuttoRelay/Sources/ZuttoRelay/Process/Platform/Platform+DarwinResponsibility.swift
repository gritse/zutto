//
//  Platform+DarwinResponsibility.swift
//  Zutto
//

#if canImport(Darwin)

import Darwin

// Starting a process that answers for itself to macOS's privacy.
//
// macOS decides what a process may reach, the local network, the microphone, another
// app, by the process that is responsible for it: the app it was started from, however
// many steps back. A process started the usual way has its parent's. One that is
// started "disclaimed" is its own, and everything it starts then has it:
//
// ```
// daemon ── posix_spawn, disclaimed ──► session ── fork ──► shell ──► programs
// responsible: itself                    itself              the session, for all of them
// ```
//
// A session that is its own stays what it is to the system when whoever started it is
// gone: the daemon restarted, switched off, or replaced by an update. One that is not
// has its programs become their own once the daemon is gone, each a program the person
// never granted anything.
//
// The system has no public call for it. `responsibility_spawnattrs_setdisclaim` is
// what Apple's own programs and other terminals use, and is looked up by name, so that
// a system without it starts the session all the same.

nonisolated extension Platform {
    /// `int responsibility_spawnattrs_setdisclaim(posix_spawnattr_t *, int)`.
    private typealias SetDisclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32

    /// The system's call, or `nil` on a system that does not have it.
    private static let setDisclaim: SetDisclaim? = {
        // `RTLD_DEFAULT`, "search every image of the process": the SDK makes it with
        // a macro Swift does not read, `((void *) -2)`, so its bits are written out.
        let everyImage = UnsafeMutableRawPointer(bitPattern: -2)

        guard let symbol = dlsym(everyImage, "responsibility_spawnattrs_setdisclaim") else {
            return nil
        }

        return unsafeBitCast(symbol, to: SetDisclaim.self)
    }()

    /// Whether a session's program asks the system's privacy as an app, which a
    /// session is started to answer for itself to: yes, on macOS.
    public static let sessionsAnswerToAnApp = true

    /// Whether a session can be started as the process that answers for itself to
    /// the system's privacy: whether this system has the call for it.
    public static let makesSessionsAnswerForThemselves = setDisclaim != nil

    /// Asks that the program these attributes start answers for itself. On a system
    /// that cannot be asked, or refuses, the attributes stay as they are and the
    /// program is started without it.
    ///
    /// - Returns: Whether the system took it.
    @discardableResult
    static func makeAnswerForItself(_ attributes: inout posix_spawnattr_t?) -> Bool {
        guard let setDisclaim else {
            return false
        }

        return setDisclaim(&attributes, 1) == 0
    }
}

#endif
