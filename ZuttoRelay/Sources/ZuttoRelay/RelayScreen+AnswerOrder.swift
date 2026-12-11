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
// - a question this terminal has no answer to, but not a sequence that only sets
//   something and happens to end like a question, as `CSI 2 SP q` does
// - output this terminal sent something back for, which the window's terminal, the
//   same emulator, sends as well, as it does for an image query or for `ESC Z`
// - a question that goes on to it for this reason, as the window owes its answer
//   too: a program that keeps asking within the while has its questions answered by
//   the window for as long as it does
//
// The answers are not told apart from what the person types on the way back, so when
// the window has answered is not known here: the while counts from when the relay read
// what the window may answer, and is long enough for the window to answer, also across
// a remote link, while a program asks its questions at once. What it costs is that
// such questions take the hop to the window and back. A window that answers nothing
// leaves them unanswered, as it does the question before them, and the order still
// holds; this terminal does not answer them after a time in its place, as the window's
// answer may still come and would then be a second one. After the while this terminal
// answers again, and a window that is detached owes nothing any more. herdr-core holds
// this terminal's answer back instead, at most 100 ms, until the window answered
// (`relay.rs` at `d214843`): a window slower than that still loses.

nonisolated extension RelayScreen {
    typealias Instant = ContinuousClock.Instant

    /// How long after the window was handed something it may answer a question still
    /// goes on to it.
    static let windowAnswerTime: Duration = .seconds(1)

    /// Whether a question this terminal read `now`, with this answer of its own, goes on
    /// to the window: when it has no answer, or when the window may still owe one. The
    /// window may then owe one for this question.
    func handsOnToTheWindow(_ question: [UInt8], answered answer: [UInt8], at now: Instant) -> Bool {
        if let windowMayAnswerUntil, now < windowMayAnswerUntil {
            windowMayAnswer(at: now)

            return true
        }

        guard answer.isEmpty else {
            return false
        }

        windowMayAnswer(if: Self.asks(question), at: now)

        return true
    }

    /// The window's terminal was handed something it may answer, now, when `isAsked`.
    func windowMayAnswer(if isAsked: Bool = true, at now: Instant) {
        guard isAsked else {
            return
        }

        windowMayAnswerUntil = now + Self.windowAnswerTime
    }

    /// Whether a sequence the splitter took for a question asks a terminal something,
    /// and is not one that only sets something with the same final byte. A string is
    /// taken for one: the splitter looked into it already.
    static func asks(_ question: [UInt8]) -> Bool {
        guard question.count > 2, question[1] == UInt8(ascii: "["), let final = question.last else {
            return true
        }

        let body = question.dropFirst(2).dropLast()
        let prefix = body.first.flatMap { privatePrefixes.contains($0) ? $0 : nil }
        let intermediates = body.filter { (0x20...0x2F).contains($0) }

        switch final {
        // Device attributes, primary, secondary and tertiary.
        case UInt8(ascii: "c"):
            return true

        // Device status, but not XTMODKEYS's `CSI > n`.
        case UInt8(ascii: "n"):
            return prefix != UInt8(ascii: ">")

        // A mode, DECRQM, but not a soft reset or a pointer mode.
        case UInt8(ascii: "p"):
            return intermediates == [UInt8(ascii: "$")]

        // XTVERSION, but not the cursor's shape or protection.
        case UInt8(ascii: "q"):
            return prefix == UInt8(ascii: ">") && intermediates.isEmpty

        // A report of the window, but not its title stack or a move.
        case UInt8(ascii: "t"):
            let first = String(decoding: body.prefix { $0 != UInt8(ascii: ";") }, as: UTF8.self)

            return prefix == nil && intermediates.isEmpty && windowReports.contains(first)

        // The kitty keyboard flags, but not a push, a pop or a set.
        case UInt8(ascii: "u"):
            return prefix == UInt8(ascii: "?")

        default:
            return true
        }
    }

    /// What may stand first in a control sequence to make it a private one.
    private static let privatePrefixes = Set("<=>?".utf8)

    /// The window operations, `CSI Ps t`, that report something.
    private static let windowReports: Set<String> = ["11", "13", "14", "15", "16", "18", "19", "20", "21"]
}
