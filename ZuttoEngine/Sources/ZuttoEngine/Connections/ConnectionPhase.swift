//
//  ConnectionPhase.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// Where the engine is with the connection to one machine. It keeps what happened, as
/// `ZuttoSSH` said it: what a screen is told of it is made where the objects are
/// written (`Shown`).
///
/// ```
/// idle ──► trying ──► open ◄──► doubted ──► unproven
///            │          │
///            ▼          ├──► resting     nothing rode it for half a minute
///          failed ◄─────┘                the network or the machine ended it
/// ```
nonisolated enum ConnectionPhase: Equatable, Sendable {
    /// Nothing is asked of the machine now: the app was not in front yet or was left,
    /// or it is not known whether this phone has a key.
    case idle

    /// A try is under way: the machine is being reached and logged in to. Whoever
    /// asks for the connection meanwhile waits for this one.
    case trying

    /// A link is there: one SSH connection, logged in.
    case open

    /// A link is there, and something that rode it got no answer: it is being proven.
    /// Nothing ended.
    case doubted

    /// No link: nothing rode it for half a minute, and the engine let it go. Nothing
    /// is wrong, and whoever asks next has it made again.
    case resting

    /// No link: it did not prove itself in time after a doubt, and was ended.
    case unproven

    /// No link: the last try failed, or the network or the machine ended the link
    /// (`ended`), and why. A machine that showed a host key which is not the kept one
    /// was asked for no login, and the key it showed is in here.
    case failed(SSHTrouble)

    /// This phone has no key that can be used, so nothing was asked of the machine.
    case withoutKey

    /// No link, and nothing is known of the machine: the app's leaving cut its try
    /// while it was held back (`ConnectionRecord.heldBackUntil`), so the try that a
    /// return would make at once is owed until then. It is shown as a machine that
    /// did not answer, and is the one case in which a machine is asked by itself: once
    /// the moment comes, if the app is in front.
    case heldBack

    /// Whether a link is there.
    var hasLink: Bool {
        switch self {
        case .open, .doubted: true
        case .idle, .trying, .resting, .unproven, .failed, .withoutKey, .heldBack: false
        }
    }

    /// The host key the machine showed, as its line, while none is kept for its place.
    var unknownHostKey: String? {
        if case .failed(.unknownHostKey(let shown)) = self {
            return shown.line
        }

        return nil
    }

    /// Whether it waits for the person to look at a host key.
    var isAboutAHostKey: Bool {
        switch self {
        case .failed(.unknownHostKey), .failed(.otherHostKey): true
        case .idle, .trying, .open, .doubted, .resting, .unproven, .failed, .withoutKey, .heldBack: false
        }
    }

    /// Whether it waits for this phone to have a key that can be used.
    var waitsForThePhoneKey: Bool {
        switch self {
        case .idle, .withoutKey: true
        case .trying, .open, .doubted, .resting, .unproven, .failed, .heldBack: false
        }
    }

    /// Whether only the person can mend it: the connection keeps such a trouble, and
    /// touches no network for the machine until the person acts.
    var waitsForThePerson: Bool {
        switch self {
        case .failed(let trouble): trouble.waitsForThePerson
        case .withoutKey: true
        case .idle, .trying, .open, .doubted, .resting, .unproven, .heldBack: false
        }
    }
}
