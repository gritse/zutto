//
//  MachineLogin.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// Where the engine is with logging in to one machine. It keeps what happened, as
/// `ZuttoSSH` said it: what a screen is told of it is made where the objects are
/// written (`Shown`).
nonisolated enum MachineLogin: Equatable, Sendable {
    /// Nothing is asked of the machine yet: the app was not in front yet, or it is not
    /// known whether this phone has a key.
    case waiting

    /// A login is under way, the one with this number. An answer to any other is of a
    /// login that was given up, and is dropped.
    case underWay(attempt: Int)

    /// The last login was taken. Its connection was ended again at once.
    case loggedIn

    /// The last login failed, and why. A machine that showed a host key which is not
    /// the kept one was asked for no login, and the key it showed is in here.
    case failed(SSHTrouble)

    /// This phone has no key that can be used, so nothing was asked of the machine.
    case withoutKey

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
        case .waiting, .underWay, .loggedIn, .failed, .withoutKey: false
        }
    }

    /// Whether it waits for this phone to have a key that can be used.
    var waitsForThePhoneKey: Bool {
        switch self {
        case .waiting, .withoutKey: true
        case .underWay, .loggedIn, .failed: false
        }
    }
}
