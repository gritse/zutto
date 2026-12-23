//
//  TitleSettle.swift
//  Zutto
//

/// Passes a tab's title on once it has held for a moment, so that a command that is
/// over at once does not make the tab's name blink: a shell that names its tab after
/// the command that runs sets a title as the command starts and takes it back at the
/// next prompt, which for `ls` is a few milliseconds later.
///
/// A title that keeps changing, as one a program animates, is still passed on, no
/// later than the longest wait after its first change. A title that is the one passed
/// on last is not passed on again: a shell takes its title back at every prompt.
final class TitleSettle {
    /// How long a title has to hold, and how long one that keeps changing waits at
    /// the most.
    nonisolated struct Times: Equatable, Sendable {
        var delay: Duration
        var longest: Duration

        /// Longer than a short command runs, and short enough not to be seen as a wait.
        static let usual = Times(delay: .milliseconds(150), longest: .milliseconds(500))
    }

    /// The one thing that waits here.
    private enum Wait {
        case title
    }

    /// Receives a title that held.
    var onSettled: (String) -> Void = { _ in }

    private let wait: Debouncer<Wait>

    /// The title that was passed on last, or `nil` when none was, or when it is not
    /// known any more whether the tab still has it.
    private var passedOn: String?

    init(_ times: Times = .usual) {
        wait = Debouncer(delay: times.delay, maxDelay: times.longest)
    }

    /// Whether nothing is on its way: no title waits, and none can be passed on any more.
    var isIdle: Bool {
        wait.isIdle
    }

    /// Takes the title the shell's side just told.
    func take(_ title: String) {
        wait.schedule(.title) { [weak self] in
            self?.pass(title)
        }
    }

    /// Drops the title that waits, without passing it on.
    func cancel() {
        wait.cancel(.title)
    }

    /// The tab may have got a title some other way, as from the session's paint or from
    /// its agent: the next title that holds is passed on, whatever it is.
    func forgetWhatWasPassedOn() {
        passedOn = nil
    }

    private func pass(_ title: String) {
        guard title != passedOn else {
            return
        }

        passedOn = title

        onSettled(title)
    }
}
