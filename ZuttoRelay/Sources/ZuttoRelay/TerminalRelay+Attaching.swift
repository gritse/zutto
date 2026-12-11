//
//  TerminalRelay+Attaching.swift
//  Zutto
//

// How long a window's terminal waits for its paint while the headless terminal may be
// in the middle of a sequence (`RelayScreen+Attaching.swift`).
//
// A sequence that was handed on in parts, as a pty's reads cut it, usually ends within
// a few milliseconds: the program wrote it whole. A program that never ends its string,
// or ends it much later, must not hold a window back for long, which shows nothing new
// meanwhile. So the wait ends by itself after `usualAttachWait`, and the paint then cuts
// the sequence short. The rest of a string the splitter follows is dropped then, for
// both terminals (`RelaySplitter.terminalWasBroughtOutOfItsSequence()`): a wait that
// runs out costs an image that is slow to come, not its text on the screen.
//
// Every attach gets a paint: one that comes while another waits waits with it, and a
// detach, what the app shows and the shell's end paint every attach that waits first.

extension TerminalRelay {
    /// 300 ms: an image of a few megabytes crosses a slow link in that time, and a
    /// window that shows its tab that much later still feels at once, a relaunch
    /// itself taking longer.
    nonisolated static let usualAttachWait: Duration = .milliseconds(300)

    /// Has the wait for the paint ended after `attachWait`, while a window's terminal
    /// waits for it, and nothing more once it does not.
    ///
    /// - Parameter inbox: Where the end of the wait is put, to be taken in its turn,
    ///   in order with the output.
    func boundTheWaitToAttach(_ inbox: RelayInbox) {
        guard screen.isWaitingToAttach else {
            attachTimer?.cancel()
            attachTimer = nil

            return
        }

        guard attachTimer == nil else {
            return
        }

        attachRound += 1

        attachTimer = Task { [round = attachRound, attachWait, sleep] in
            do {
                try await sleep(attachWait)
            } catch {
                return
            }

            inbox.put(.windowAttachIsDue(round: round))
        }
    }

    /// Whether the window is to get something of this input in its place, which a
    /// paint that waits would come after: what the app shows, the shell's end, which
    /// never ends its sequence, and that the window's terminal is gone, which it may
    /// hear only after the paint of each attach it asked for (`RelayedShell`).
    nonisolated static func endsAWaitToAttach(_ input: RelayInput) -> Bool {
        switch input {
        case .appPrinted, .shellFailedToStart, .shellExited, .windowDetached, .windowDisconnected:
            true

        default:
            false
        }
    }
}
