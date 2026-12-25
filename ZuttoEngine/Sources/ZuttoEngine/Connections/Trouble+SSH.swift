//
//  Trouble+SSH.swift
//  ZuttoEngine
//

internal import ZuttoSSH

nonisolated extension Trouble {
    /// What a screen is told of a login that failed, by what `ZuttoSSH` says of it:
    /// every case is named, so that the compiler asks for a new one.
    ///
    /// `nil` for a login that was cancelled, which is never shown.
    init?(of trouble: SSHTrouble, isTriedAgain: Bool = false) {
        let kind: Kind
        var stage: ConnectionStage?
        var isEd25519InPlaceOfAnotherKind = false

        switch trouble {
        case .offline:
            kind = .offline

        case .localNetworkDenied:
            kind = .localNetworkDenied

        case .unknownName:
            kind = .unknownName

        case .noAnswer:
            kind = .noAnswer

        case .refused:
            kind = .nothingListens

        case .notSSH, .nothingInCommon:
            kind = .noSSHInCommon

        case .unknownHostKey:
            kind = .hostKeyUnknown

        // The library asks for an Ed25519 key first, so a machine that got one later
        // shows it where its key of another kind was kept, and looks changed: that is
        // likelier an update than an attack. Any other change of kind is not.
        case .otherHostKey(let shown, let kept):
            kind = .hostKeyChanged
            isEd25519InPlaceOfAnotherKind = shown.kind == "ssh-ed25519" && kept.kind != "ssh-ed25519"

        case .loginRefused:
            kind = .loginRefused

        // The key is gone, locked or refuses this use, and nothing was asked of the
        // machine with it.
        case .keyCannotSign:
            kind = .phoneKeyUnusable

        // The machine was reached, so it is the login that got no answer.
        case .tooSlow:
            kind = .noAnswer
            stage = .login

        case .ended:
            kind = .connectionLost

        // `ZuttoSSH` says these of a program that was not run, never of a try, so no
        // connection's phase has one: they are kept beside it
        // (`ConnectionRecord.notRun`), and said as the agent's trouble
        // (`Standing+Agent.swift`). Asked here all the same, they read as a
        // connection that did not last.
        case .channelRefused, .commandRefused, .programNotStarted:
            kind = .connectionLost
            stage = .login

        case .cancelled:
            return nil
        }

        self.init(kind, at: stage, isTriedAgain: isTriedAgain, isEd25519InPlaceOfAnotherKind: isEd25519InPlaceOfAnotherKind)
    }
}
