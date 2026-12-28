//
//  RelayScreen+Reading.swift
//  Zutto
//

// Reading what the shell printed: what of it goes on to the window, and what the
// terminal answered.

nonisolated extension RelayScreen {
    /// Reads the next bytes the shell printed, which it does `now`.
    ///
    /// - Returns: What goes on to the window, and the answers that go back to the shell.
    func read(_ bytes: ArraySlice<UInt8>, at now: Instant = .now) -> (window: [UInt8], answers: [UInt8]) {
        var window: [UInt8] = []
        var answers: [UInt8] = []

        window.reserveCapacity(bytes.count)
        lookAtThePictures()

        for piece in splitter.split(bytes) {
            switch piece {
            case .output(let bytes):
                let sent = ask(bytes)

                if hasWindow {
                    window.append(contentsOf: bytes)
                    windowMayAnswer(if: !sent.isEmpty, at: now)
                } else {
                    answers.append(contentsOf: sent)
                }

            case .question(let bytes):
                let answer = ask(bytes)

                if !hasWindow {
                    answers.append(contentsOf: answer)
                } else if handsOnToTheWindow(bytes, answered: answer, at: now) {
                    window.append(contentsOf: bytes)
                } else {
                    window.append(contentsOf: Self.stringTerminator)
                    answers.append(contentsOf: answer)
                }

            // A picture of the session's that is unfinished would take it in.
            case .applicationCommand:
                window.append(contentsOf: pictures?.giveUpTheBegunPicture() ?? [])

            // From here on the window's terminal gets what is read.
            case .betweenSequences:
                if isWaitingToAttach {
                    paintsWhereTheWaitEnded = attachNow(atTheEndOfASequence: true)
                }
            }
        }

        dropThePicturesThatChanged()

        return (window, answers)
    }
}
