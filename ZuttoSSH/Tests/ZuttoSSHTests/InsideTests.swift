//
//  InsideTests.swift
//  Zutto
//

import CryptoKit
import Network
import NIOCore
import NIOSSH
import NIOTransportServices
import Testing
@testable import ZuttoSSH

/// What no server of a test can be made to do, shown on the package's own parts: an
/// error that carries what must not leave, a host key that changes when keys are
/// exchanged again, and a key that cannot sign.
@Suite(.timeLimit(.minutes(1)))
struct InsideTests {
    private struct Loud: Error, CustomStringConvertible {
        let description: String
    }

    /// What is said of an error is its kind. The SSH library's own description of
    /// one carries what it was about, which is the control here; this package's
    /// trouble carries host keys; and any other error's words are cut and cleaned.
    @Test func whatIsSaidOfAnErrorIsItsKindAndNothingItCarries() {
        do {
            _ = try NIOSSHPublicKey(openSSHPublicKey: "a-kind-nobody-has what-was-typed")
            Issue.record("the library read a key out of that")
        } catch {
            // The control: the library's own words say more than the kind.
            #expect(String(describing: error).hasPrefix("NIOSSHError.invalidOpenSSHPublicKey: "))
            #expect(LinkWords.words(for: error) == "NIOSSHError.invalidOpenSSHPublicKey")
        }

        let shown = SSHHostKey.another()
        let kept = SSHHostKey.another()

        #expect(LinkWords.words(for: SSHTrouble.otherHostKey(shown: shown, kept: kept)) == "SSHTrouble.otherHostKey")
        #expect(LinkWords.words(for: SSHTrouble.unknownHostKey(shown)) == "SSHTrouble.unknownHostKey")

        let loud = LinkWords.words(for: Loud(description: "it said\u{1B}[2J\r\nmore\u{7}" + String(repeating: "x", count: 1000)))

        #expect(loud.hasPrefix("it said[2Jmore"))
        #expect(loud.count == LinkWords.longest)
    }

    /// The host key is asked again each time keys are exchanged. The kept one is
    /// taken again; another is refused there, and what the connection then says of
    /// its end names no key.
    @Test func aHostKeyThatChangesAtALaterExchangeIsRefusedThere() async throws {
        let loop = NIOTSEventLoopGroup.singleton.next()
        let kept = SSHHostKey.another()
        let other = SSHHostKey.another()
        let attempt = LoginAttempt(loop: loop, limits: .short)
        let check = HostKeyCheck(kept: kept, attempt: attempt)

        let first = loop.makePromise(of: Void.self)

        check.validateHostKey(hostKey: try NIOSSHPublicKey(openSSHPublicKey: kept.line), validationCompletePromise: first)
        try await first.futureResult.get()

        // The login is done, and the keys are exchanged again, twice.
        attempt.succeed()
        try await attempt.done.get()

        let again = loop.makePromise(of: Void.self)

        check.validateHostKey(hostKey: try NIOSSHPublicKey(openSSHPublicKey: kept.line), validationCompletePromise: again)
        try await again.futureResult.get()

        let later = loop.makePromise(of: Void.self)

        check.validateHostKey(hostKey: try NIOSSHPublicKey(openSSHPublicKey: other.line), validationCompletePromise: later)

        do {
            try await later.futureResult.get()
            Issue.record("another host key was taken at a later exchange")
        } catch {
            #expect(error as? SSHTrouble == .otherHostKey(shown: other, kept: kept))

            let fate = LinkFate()

            fate.failed(error)

            #expect(fate.finish() == .broke("SSHTrouble.otherHostKey"))
        }
    }

    /// Without a path the phone is offline. With one, a network that has no way to the machine is
    /// a machine that does not answer, as at an address behind a VPN that is off.
    @Test func aNetworkWithoutAWayToTheMachineIsNoPhoneThatIsOffline() async {
        let attempt = LoginAttempt(loop: NIOTSEventLoopGroup.singleton.next(), limits: .short)

        attempt.waits(for: .posix(.ENETUNREACH))
        #expect(attempt.troubleBeforeConnection(nil) == .noAnswer)
        #expect(attempt.troubleBeforeConnection(NWError.posix(.ENETUNREACH)) == .noAnswer)

        attempt.waits(for: .posix(.ENETDOWN))
        #expect(attempt.troubleBeforeConnection(nil) == .offline)

        attempt.fail(.cancelled)
        _ = try? await attempt.done.get()
    }

    /// From when the key is offered until the machine answers, the SSH library has
    /// the key sign, and an error that is neither the library's nor the network's is
    /// the key's own. Before that, and for those two, an error is what it was. A key
    /// that really refuses is in `SecureEnclaveTests`, where a Mac has one.
    @Test func anErrorWhileTheKeySignsIsAKeyThatCannotSign() async {
        let loop = NIOTSEventLoopGroup.singleton.next()
        let attempt = LoginAttempt(loop: loop, limits: .short)

        attempt.connected(on: loop)

        #expect(attempt.trouble(of: CryptoKitError.authenticationFailure) != .keyCannotSign)

        attempt.offersKey()

        #expect(attempt.trouble(of: CryptoKitError.authenticationFailure) == .keyCannotSign)
        #expect(attempt.trouble(of: Loud(description: "the key is locked")) == .keyCannotSign)
        #expect(attempt.trouble(of: ChannelError.eof) == .ended(.broke("it is closed")))
        #expect(attempt.trouble(of: SSHTrouble.loginRefused) == .loginRefused)

        attempt.fail(.cancelled)
        _ = try? await attempt.done.get()
    }
}
