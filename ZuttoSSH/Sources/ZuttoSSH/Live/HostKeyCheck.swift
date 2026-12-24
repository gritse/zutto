//
//  HostKeyCheck.swift
//  Zutto
//

internal import NIOCore
internal import NIOSSH

/// Takes the one host key that was kept for the machine, and no other. It is asked at
/// the first exchange of keys and again each time the machine renews them, and answers
/// from the kept key each time, at once: nobody is asked anything in the middle of
/// an exchange.
final class HostKeyCheck: NIOSSHClientServerAuthenticationDelegate {
    private let kept: SSHHostKey?
    private let attempt: LoginAttempt

    init(kept: SSHHostKey?, attempt: LoginAttempt) {
        self.kept = kept
        self.attempt = attempt
    }

    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        let shown = SSHHostKey(hostKey)

        attempt.sawHostKey()

        guard let kept else {
            refuse(.unknownHostKey(shown), validationCompletePromise)

            return
        }

        guard shown == kept else {
            refuse(.otherHostKey(shown: shown, kept: kept), validationCompletePromise)

            return
        }

        validationCompletePromise.succeed()
    }

    private func refuse(_ trouble: SSHTrouble, _ promise: EventLoopPromise<Void>) {
        attempt.fail(trouble)
        promise.fail(trouble)
    }
}
