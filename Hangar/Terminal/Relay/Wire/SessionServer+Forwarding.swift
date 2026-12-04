//
//  SessionServer+Forwarding.swift
//  Hangar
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
// A window that connects to a session that ran before gets no bytes of output before
// its paint, and needs no rule here for that: the session side shows a tab without a
// window's terminal nothing, from where the window before went to where the next one
// attaches.

extension SessionServer {
    /// Hands on one output, all of its frames at once, and settles what of it the
    /// window will not give back.
    func forward(_ output: RelayOutput) {
        tellOfTheShell(with: output)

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

        send(.output(output))

        guard case .shellPrinted(let bytes, let read) = output else {
            return
        }

        // The window gives back the bytes it gets. The rest of what the shell printed
        // for them never travels, so nobody else gives it back: a question that was
        // answered here, and everything while the tab has no terminal. It can be less
        // than nothing, when bytes that were held back for an earlier output go out.
        connection?.unshown += bytes.count

        if read != bytes.count {
            session.giveBack(read - bytes.count)
        }
    }

    /// Tells whoever runs the session that its shell is gone, when an output says so.
    private func tellOfTheShell(with output: RelayOutput) {
        switch output {
        case .shellExited, .shellFailedToStart:
            onEvent(.shellEnded)

        default:
            break
        }
    }
}
