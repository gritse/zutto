//
//  SessionPipes.swift
//  Hangar
//

import Darwin
import HangarRelay

/// The two pipes between the app and a program that carries the session protocol:
/// one becomes the program's standard input, the other its standard output, and the
/// app keeps the other end of each.
///
/// ```
/// app ── toChild ──► childInput ── hangar-session
/// app ◄─ fromChild ── childOutput ─ hangar-session
/// ```
///
/// All four descriptors are closed when a program is started. The process still gets
/// its two: they are put on its standard input and output when it is started, and
/// those copies stay open. No other program gets any of them, and that matters: a
/// shell that a tab's terminal view starts would otherwise hold the app's end of
/// another tab's pipe, and that session would not see the app go.
///
/// Make it on the main actor, where the app starts its own shells, so that none is
/// started between the making of a pipe and the setting of its flag.
nonisolated struct SessionPipes {
    /// What the process reads its requests from.
    let childInput: Int32

    /// Where the app writes the requests.
    let toChild: Int32

    /// What the process writes to.
    let childOutput: Int32

    /// Where the app reads what the session tells.
    let fromChild: Int32

    init() throws(SessionLaunchError) {
        let requests = try Self.pipe()
        let answers: (reading: Int32, writing: Int32)

        do throws(SessionLaunchError) {
            answers = try Self.pipe()
        } catch {
            close(requests.reading)
            close(requests.writing)

            throw error
        }

        childInput = requests.reading
        toChild = requests.writing
        childOutput = answers.writing
        fromChild = answers.reading
    }

    /// Closes the ends the process has, once it runs: from then on the process alone
    /// holds them, so that its end is what the app reads when it is gone.
    func closeChildEnds() {
        close(childInput)
        close(childOutput)
    }

    /// Closes all four, when no process was started.
    func closeAll() {
        closeChildEnds()

        close(toChild)
        close(fromChild)
    }

    /// One pipe, with both ends closed when a program is started.
    private static func pipe() throws(SessionLaunchError) -> (reading: Int32, writing: Int32) {
        var descriptors: [Int32] = [-1, -1]

        guard Darwin.pipe(&descriptors) == 0 else {
            throw .pipes(errno: errno)
        }

        for descriptor in descriptors {
            DescriptorFlags.setCloseOnExec(descriptor)
        }

        return (descriptors[0], descriptors[1])
    }
}
