//
//  RelayScreen+AnswerOrder.swift
//  Zutto
//

// Keeping the answers in the order of the questions.
//
// A program that asks two questions takes the answers in the order it asked, and some
// read meaning into that order. The usual test for images is a kitty graphics query
// followed by `CSI c`: an answer to `CSI c` that comes first means that the terminal
// has no images. The query goes on to the window, which answers a hop later; were
// `CSI c` answered here, its answer would come first.
//
// So while the window may still owe an answer, a question goes on to the window even
// when this terminal has an answer to it, and the window's terminal answers both, in
// order. That is the case for a while after the window was handed something it may
// answer:
//
// - a question this terminal has no answer to
// - output this terminal sent something back for, which the window's terminal, the
//   same emulator, sends as well, as it does for an image query or for `ESC Z`
// - a question that goes on to it for this reason
//
// The answers are not told apart from what the person types on the way back, so when
// the window has answered is not known here: the while is long enough for the window
// to answer, also across a remote link, and a program asks its questions at once.
// What it costs is that such questions take the hop to the window and back. A window
// that answers nothing leaves them unanswered, as it does the question before them,
// and the order still holds. After the while, and with another window's terminal,
// this terminal answers again: a window that was attached since owes nothing.
// herdr-core holds this terminal's answer back instead, at most 100 ms, until the
// window answered (`relay.rs` at `d214843`): a window slower than that still loses.

nonisolated extension RelayScreen {
    /// How long after the window was handed something it may answer a question still
    /// goes on to it.
    static let windowAnswerTime: Duration = .seconds(1)

    /// Whether the window's terminal may still owe the program an answer.
    func windowMayOweAnAnswer(at now: ContinuousClock.Instant) -> Bool {
        guard let windowMayAnswerUntil else {
            return false
        }

        return now < windowMayAnswerUntil
    }

    /// The window's terminal was handed something it may answer, now, when `isAsked`.
    func windowMayAnswer(if isAsked: Bool = true, at now: ContinuousClock.Instant) {
        guard isAsked else {
            return
        }

        windowMayAnswerUntil = now + Self.windowAnswerTime
    }
}
