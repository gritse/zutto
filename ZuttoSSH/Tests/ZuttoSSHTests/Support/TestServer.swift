//
//  TestServer.swift
//  Zutto
//

import CryptoKit
import Foundation
import NIOCore
import NIOSSH
import NIOTransportServices
import Synchronization
import ZuttoSSH

/// An SSH server inside the test, on a port of 127.0.0.1 the system chooses, made with
/// the SSH library's own server side: for what a server can be made to say, which a
/// real `sshd` says only by chance or never. Its programs are played by
/// `TestServerProgram`, by the command's words.
final class TestServer: Sendable {
    /// How the server takes a login.
    enum Login: Sendable {
        /// It takes these keys, as lines of `authorized_keys`, and no other.
        case takes([String])

        /// It never answers the request.
        case neverAnswers
    }

    /// The least a peer may say it takes in one packet (RFC 4253, 6.1). A channel's
    /// window is 64 of them.
    static let smallestPacket = 32768

    let port: Int
    let hostKey: SSHHostKey

    private let listener: any Channel
    private let notes: TestServerNotes

    /// - Parameters:
    ///   - login: Which logins it takes.
    ///   - channels: How many channels it takes on one connection: one more is
    ///     refused.
    init(login: Login, channels: Int = 10) async throws {
        let key = Curve25519.Signing.PrivateKey()
        let hostKey = NIOSSHPrivateKey(ed25519Key: key)
        let notes = TestServerNotes()

        self.notes = notes
        self.hostKey = SSHHostKey(line: String(openSSHPublicKey: hostKey.publicKey))!

        listener = try await NIOTSListenerBootstrap(group: NIOTSEventLoopGroup.singleton)
            .childChannelInitializer { channel in
                channel.eventLoop.makeCompletedFuture {
                    notes.connected(channel)

                    var configuration = SSHServerConfiguration(
                        hostKeys: [hostKey],
                        userAuthDelegate: TestServerLogin(login: login, notes: notes)
                    )

                    // The smallest window the library gives a channel, 2 MiB, so that a
                    // test that fills it has little to move.
                    configuration.maximumPacketSize = Self.smallestPacket

                    let ssh = NIOSSHHandler(role: .server(configuration), allocator: channel.allocator) { child, _ in
                        child.eventLoop.makeCompletedFuture {
                            guard notes.takeChannel(of: channels) else {
                                throw TestServerRefusal()
                            }

                            try child.pipeline.syncOperations.addHandler(TestServerProgram(notes: notes))
                        }
                    }

                    try channel.pipeline.syncOperations.addHandlers([ssh, TestServerErrors()])
                }
            }
            .bind(host: "127.0.0.1", port: 0)
            .get()

        port = listener.localAddress?.port ?? 0
    }

    deinit {
        notes.cut()
        notes.giveUpLogins()
        listener.close(promise: nil)
    }

    /// The server as a test connects to it, with the host key it has, another, or
    /// none.
    func server(hostKey: SSHHostKey?, user: String = "somebody") -> SSHServer {
        SSHServer(host: "127.0.0.1", port: port, user: user, hostKey: hostKey)
    }

    /// The users that asked to log in so far.
    var users: [String] {
        notes.users
    }

    /// How many connections there are now.
    var connections: Int {
        notes.open
    }

    /// How many programs' channels are open now.
    var programs: Int {
        notes.programs
    }

    /// How many bytes its programs' output has left it so far.
    var sent: Int {
        notes.sent
    }

    /// Ends every connection from the server's side, as a server that went away.
    func cutConnections() {
        notes.cut()
    }

    func stop() async {
        notes.cut()
        notes.giveUpLogins()
        try? await listener.close()
    }
}
