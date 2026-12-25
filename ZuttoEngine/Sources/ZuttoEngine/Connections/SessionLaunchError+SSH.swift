//
//  SessionLaunchError+SSH.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoSSH

nonisolated extension SessionLaunchError {
    /// What whoever asked for a machine's connection is told when it could not be
    /// made, in the shared library's words: a way that waits for the person, which is
    /// never tried again by itself, or a machine not reached.
    ///
    /// The reason is the trouble's kind as one word. It goes to the log in the open
    /// and into the catalog's state, so nothing a trouble carries is in it: no host,
    /// no user, no key and no text of a machine's.
    ///
    /// A program the machine did not run on a link that works has a word of its own:
    /// the machine was reached, which a screen's kinds of trouble have no word for.
    init(_ trouble: SSHTrouble) {
        let word = switch trouble {
        case .commandRefused: Self.commandRefused
        case .programNotStarted: Self.programNotStarted
        default: Trouble(of: trouble)?.kind.rawValue ?? Self.givenUp
        }

        self = trouble.waitsForThePerson ? .needsThePerson(reason: word) : .hostNotReached(reason: word)
    }

    /// The app is left: no connection is made.
    static let away = SessionLaunchError.hostNotReached(reason: "away")

    /// The machine's record changed or went, and this was its connection before.
    static let connectionOver = SessionLaunchError.hostNotReached(reason: "connectionOver")

    /// The link a program was to ride is gone.
    static let linkGone = SessionLaunchError.hostNotReached(reason: Trouble.Kind.connectionLost.rawValue)

    /// The machine is held back: it was asked for a login it did not take a moment
    /// ago, or the app's leaving cut its tries too often.
    static let heldBack = SessionLaunchError.hostNotReached(reason: "heldBack")

    /// It is not known yet whether this phone has a key.
    static let phoneKeyAwaited = SessionLaunchError.hostNotReached(reason: "phoneKeyAwaited")

    /// This phone has no key it can use.
    static let phoneKeyUnusable = SessionLaunchError.needsThePerson(reason: Trouble.Kind.phoneKeyUnusable.rawValue)

    /// The word for what was given up by whoever asked: a task that was cancelled.
    private static let givenUp = "givenUp"

    /// The words for a program that the machine did not run on a link that is there:
    /// it refused the command, or said nothing in time.
    private static let commandRefused = "commandRefused"
    private static let programNotStarted = "programNotStarted"
}
