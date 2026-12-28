//
//  RelayScreen+Attaching.swift
//  Zutto
//

// A window's terminal that attaches, and the paint it waits for.
//
// The paint brings this terminal out of any sequence it is in (`paint()`). A sequence
// the shell is in the middle of printing, an image or a long clipboard command that
// was handed on before its end, would be cut short in both terminals. So while this
// terminal may be inside one (`RelaySplitter`'s `isBetweenSequences`), the window's
// terminal waits for its paint: until the splitter says that the terminal is out of
// it, in the middle of a read if need be, or until the relay ends the wait
// (`TerminalRelay+Attaching.swift`), whichever comes first. A paint that comes when the
// wait ends early cuts the sequence short, and the rest of a string the splitter
// follows is dropped for both terminals, so that it does not show as text.
//
// Meanwhile the tab counts as one without a window's terminal: what the shell prints
// is read here alone and answered here, and the paint covers it. What is read after
// the place where the wait ended goes on to the window, after the paint. So the
// window's terminal gets everything once.
//
// Every attach gets a paint, also one that comes while another waits: the window
// counts them, and its view takes over with the paint of its last one.

nonisolated extension RelayScreen {
    /// Whether a window's terminal waits for its paint.
    var isWaitingToAttach: Bool {
        waitingAttaches > 0
    }

    /// A window's terminal shows the tab from here on.
    ///
    /// - Returns: The paint that brings that terminal to where this one is, or none
    ///   when this one may be in the middle of a sequence, or another attach waits
    ///   already: the paints then come when the wait ends, one for each attach.
    func attach() -> [RelayPaint] {
        guard !isWaitingToAttach else {
            waitingAttaches += 1

            return []
        }

        guard splitter.isBetweenSequences else {
            waitingAttaches = 1
            hasWindow = false
            pictures = nil
            windowMayAnswerUntil = nil
            splitter.marksTheEndOfASequence = true

            return []
        }

        return attachNow(atTheEndOfASequence: false)
    }

    /// Ends the wait for the paints, when attaches wait for them.
    ///
    /// - Returns: A paint for each attach that waited, which cuts a sequence this
    ///   terminal is still in short.
    func endTheWaitToAttach() -> [RelayPaint] {
        guard isWaitingToAttach else {
            return []
        }

        return attachNow(atTheEndOfASequence: false)
    }

    /// The paints built where the wait ended in the middle of a read, once.
    func takePaintsWhereTheWaitEnded() -> [RelayPaint] {
        defer {
            paintsWhereTheWaitEnded = []
        }

        return paintsWhereTheWaitEnded
    }

    /// Paints the window's terminal now, which shows the tab from here on.
    ///
    /// - Parameter atTheEndOfASequence: Whether the splitter marked this place as one
    ///   where this terminal is between sequences again. What the splitter knows of
    ///   what it split after it then stays as it is.
    /// - Returns: The paint, once for each attach that waited for it, and once for an
    ///   attach that did not wait.
    func attachNow(atTheEndOfASequence: Bool) -> [RelayPaint] {
        let attaches = max(waitingAttaches, 1)

        waitingAttaches = 0
        splitter.marksTheEndOfASequence = false
        hasWindow = true

        // The terminal counts as looked at again, without saying so: the window's
        // terminal tells a program that listens when it has the keyboard.
        _ = setFocus(true)

        let paint = atTheEndOfASequence ? paintAsItIs() : paint()

        // The splitter did so itself at a place it marked, which it read past.
        if !atTheEndOfASequence {
            splitter.graphics.anotherTerminalReads()
        }

        queueThePictures()

        return Array(repeating: paint, count: attaches)
    }
}
