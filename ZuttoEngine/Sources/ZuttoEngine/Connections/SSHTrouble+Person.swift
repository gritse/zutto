//
//  SSHTrouble+Person.swift
//  ZuttoEngine
//

internal import ZuttoSSH

nonisolated extension SSHTrouble {
    /// Whether only the person can mend it, so that asking the machine again changes
    /// nothing until they did something: trusted its host key, put this phone's key
    /// there, unlocked the phone, or changed where the machine is. A machine may ban
    /// whoever keeps offering a key it refuses. Every case is named, so that the
    /// compiler asks for a new one.
    var waitsForThePerson: Bool {
        switch self {
        case .notSSH, .nothingInCommon, .unknownHostKey, .otherHostKey, .loginRefused, .keyCannotSign:
            true

        case .offline, .localNetworkDenied, .unknownName, .noAnswer, .refused, .tooSlow:
            false

        case .channelRefused, .commandRefused, .programNotStarted, .ended, .cancelled:
            false
        }
    }

    /// Whether a return to the app asks a machine again whose connection keeps this
    /// trouble, unless the machine is held back then: what leaving the app may have
    /// mended. A key that did not sign does once the phone is unlocked, which a
    /// return follows, and a login the machine refused may be taken once the key was
    /// put there. A host key, and a server this app cannot speak with, are as they
    /// were.
    var isAskedAgainAtAReturn: Bool {
        switch self {
        case .keyCannotSign, .loginRefused:
            true

        case .notSSH, .nothingInCommon, .unknownHostKey, .otherHostKey:
            false

        case .offline, .localNetworkDenied, .unknownName, .noAnswer, .refused, .tooSlow:
            false

        case .channelRefused, .commandRefused, .programNotStarted, .ended, .cancelled:
            false
        }
    }
}
