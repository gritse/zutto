//
//  TestServerLogin.swift
//  Zutto
//

import NIOCore
import NIOSSH

/// The login of the test's server.
final class TestServerLogin: NIOSSHServerUserAuthenticationDelegate {
    let supportedAuthenticationMethods: NIOSSHAvailableUserAuthenticationMethods = .publicKey

    private let login: TestServer.Login
    private let notes: TestServerNotes

    init(login: TestServer.Login, notes: TestServerNotes) {
        self.login = login
        self.notes = notes
    }

    func requestReceived(
        request: NIOSSHUserAuthenticationRequest,
        responsePromise: EventLoopPromise<NIOSSHUserAuthenticationOutcome>
    ) {
        notes.asked(by: request.username)

        switch (login, request.request) {
        case (.neverAnswers, _):
            notes.keep(responsePromise)

        case (.takes(let keys), .publicKey(let offered)):
            responsePromise.succeed(keys.contains(String(openSSHPublicKey: offered.publicKey)) ? .success : .failure)

        default:
            responsePromise.succeed(.failure)
        }
    }
}
