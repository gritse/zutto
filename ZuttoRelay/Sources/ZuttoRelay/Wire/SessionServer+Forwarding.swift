//
//  SessionServer+Forwarding.swift
//  Zutto
//

// What the session has for a window, handed on to the one that is connected. The
// session goes on telling while no window is there, and what it tells is in one
// stream whoever is connected. So what is settled here is whose an output is, and who
// gives back what the shell printed.
//
// An output is the connected window's from the place where the session took in that
// this window connected, which the session marks (`RelayOutput.windowConnected`).
// What comes before is for nobody. That matters when one window follows another
// closely, as when a second copy of the app takes a session over: the news that the
// first window is gone comes out after the second one said hello, and would take the
// second one's terminal away.
//
// One thing from before that place is still the window's: that the shell ended. A
// window that connects while the shell ends would otherwise never hear of it, and
// show a terminal nothing runs in for good. It is told right after its place.
//
// A window that connects to a session that ran before gets no bytes of output before
// its paint, and needs no rule here for that: the session side shows a tab without a
// window's terminal nothing, from where the window before went to where the next one
// attaches.
//
// What a program reported of itself comes from the session with when each state of a
// record began, which is for the watchers. The window is sent the records without the
// times, as its terminal read them: its stream is byte for byte what it was before a
// session took times.

extension SessionServer {
    /// Hands on one output, all of its frames at once, and settles what of it the
    /// window will not give back.
    func forward(_ output: RelayOutput) {
        tellWatchers(of: output)
        noteTheShellsEnd(with: output)
        noteForTyping(output)

        // For the watchers alone: a window has the folder from its agent, which
        // looks where the shell is when it hears this.
        if case .directoryReported = output {
            return
        }

        if case .windowConnected = output {
            awaitedWindows = max(awaitedWindows - 1, 0)
        }

        // No window, one that has not said who it is, or an output from before the
        // session knew of it: nobody gets it, and what the shell printed for it is
        // given back whole, because nobody else will.
        guard let served = connection, served.agreement != nil, awaitedWindows == 0 else {
            if case .shellPrinted(_, let read) = output {
                session.giveBack(read)
            }

            return
        }

        send(.output(Self.forAWindow(output)))

        switch output {
        case .shellPrinted(let bytes, let read):
            // The window gives back the bytes it gets. The rest of what the shell
            // printed for them never travels, so nobody else gives it back: a
            // question that was answered here, and everything while the tab has no
            // terminal. It can be less than nothing, when bytes that were held back
            // for an earlier output go out.
            connection?.unshown += bytes.count

            if read != bytes.count {
                session.giveBack(read - bytes.count)
            }

        case .shellExited, .shellFailedToStart:
            connection?.knowsTheShellEnded = true

        // The window's place: what it missed of the shell's end follows it.
        case .windowConnected:
            tellOfTheShellsEndIfMissed()

        default:
            break
        }
    }

    /// An output as a window is sent it: what a program reported without the times
    /// its states began, and everything else as it is.
    private static func forAWindow(_ output: RelayOutput) -> RelayOutput {
        guard case .programStatusChanged(let records) = output else {
            return output
        }

        return .programStatusChanged(records.map(\.withoutTimes))
    }

    /// Keeps how the shell ended, and tells whoever runs the session that it did.
    private func noteTheShellsEnd(with output: RelayOutput) {
        switch output {
        case .shellExited, .shellFailedToStart:
            shellEnd = output
            onEvent(.shellEnded)

        default:
            break
        }
    }

    /// Tells the window that the shell ended, when that came out before the
    /// window's place in the outputs and so was not handed to it.
    private func tellOfTheShellsEndIfMissed() {
        guard let shellEnd, connection?.knowsTheShellEnded == false else {
            return
        }

        send(.output(shellEnd))
        connection?.knowsTheShellEnded = true
    }
}
