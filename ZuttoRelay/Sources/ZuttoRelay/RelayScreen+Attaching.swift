//
//  RelayScreen+Attaching.swift
//  Zutto
//

// A window's terminal that attaches, and the paint it waits for.
//
// The paint brings this terminal out of any sequence it is in (`paint()`). A sequence
// the shell is in the middle of printing, an image or a long clipboard command that
// was handed on before its end, would be cut short in both terminals, and the rest of
// it shown as text. So while this terminal may be inside one (`RelaySplitter`'s
// `isBetweenSequences`), the window's terminal waits for its paint: until the splitter
// says that the terminal is out of it, in the middle of a read if need be, or until
// the relay ends the wait (`TerminalRelay+Attaching.swift`), whichever comes first.
//
// Meanwhile the tab counts as one without a window's terminal: what the shell prints
// is read here alone and answered here, and the paint covers it. What is read after
// the place where the wait ended goes on to the window, after the paint. So the
// window's terminal gets everything once.

nonisolated extension RelayScreen {
    /// A window's terminal shows the tab from here on.
    ///
    /// - Returns: The paint that brings that terminal to where this one is, or `nil`
    ///   when this one may be in the middle of a sequence: the paint then comes when
    ///   the wait ends.
    func attach() -> RelayPaint? {
        guard splitter.isBetweenSequences else {
            isWaitingToAttach = true
            hasWindow = false
            windowMayAnswerUntil = nil
            splitter.marksTheEndOfASequence = true

            return nil
        }

        return attachNow()
    }

    /// Ends the wait for the paint, when a window's terminal waits for it.
    ///
    /// - Returns: The paint, which cuts a sequence this terminal is still in short.
    func endTheWaitToAttach() -> RelayPaint? {
        guard isWaitingToAttach else {
            return nil
        }

        return attachNow()
    }

    /// The paint built where the wait ended in the middle of a read, once.
    func takePaintWhereTheWaitEnded() -> RelayPaint? {
        defer {
            paintWhereTheWaitEnded = nil
        }

        return paintWhereTheWaitEnded
    }

    /// The window's terminal is gone, or waits no more.
    func stopWaitingToAttach() {
        isWaitingToAttach = false
        splitter.marksTheEndOfASequence = false
    }

    /// Paints the window's terminal now, which shows the tab from here on.
    func attachNow() -> RelayPaint {
        stopWaitingToAttach()

        hasWindow = true

        // The terminal counts as looked at again, without saying so: the window's
        // terminal tells a program that listens when it has the keyboard.
        _ = setFocus(true)

        return paint()
    }
}
