//
//  KeyOffer.swift
//  Zutto
//

internal import NIOCore
internal import NIOSSH

/// Offers the one key, once. The SSH library says nothing when no more is offered: the
/// connection would just wait. So this says that the login was refused, when it is
/// asked a second time or the machine takes no key at all.
final class KeyOffer: NIOSSHClientUserAuthenticationDelegate {
    private let user: String
    private let signer: SSHSigner
    private let attempt: LoginAttempt

    private var wasOffered = false

    init(user: String, signer: SSHSigner, attempt: LoginAttempt) {
        self.user = user
        self.signer = signer
        self.attempt = attempt
    }

    func nextAuthenticationType(
        availableMethods: NIOSSHAvailableUserAuthenticationMethods,
        nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
    ) {
        guard !wasOffered, availableMethods.contains(.publicKey) else {
            attempt.fail(.loginRefused)
            nextChallengePromise.succeed(nil)

            return
        }

        wasOffered = true
        attempt.offersKey()

        nextChallengePromise.succeed(
            NIOSSHUserAuthenticationOffer(username: user, serviceName: "", offer: .privateKey(.init(privateKey: signer.key)))
        )
    }
}
