//
//  SecureEnclaveTests.swift
//  Zutto
//

#if os(macOS)
import CryptoKit
import Foundation
import LocalAuthentication
import Security
import Testing
import ZuttoSSH

/// A key the Secure Enclave keeps, as the iPhone's is to be. Only a Mac that has a
/// Secure Enclave runs these: a virtual Mac and the Simulator have none, and are left
/// out. The keys are made for the test and kept nowhere.
@Suite(.enabled(if: SecureEnclave.isAvailable, "this Mac has no Secure Enclave"), .timeLimit(.minutes(1)))
struct SecureEnclaveTests {
    @Test func aKeyOfTheSecureEnclaveLogsIn() async throws {
        let signer = SSHSigner(secureEnclave: try SecureEnclave.P256.Signing.PrivateKey())
        let server = try await TestServer(login: .takes([signer.publicKey]))

        #expect(signer.publicKey.hasPrefix("ecdsa-sha2-nistp256 "))

        let link = try await SSHConnector().link(to: server.server(hostKey: server.hostKey, user: "me"), as: signer, limits: .short)

        #expect(server.users == ["me"])

        link.close()
        await server.stop()
    }

    /// A key that signs only with the person there, and nobody may be asked: the
    /// Secure Enclave refuses to sign, without a window. That is said as a key that
    /// cannot sign, not as a connection that broke, and no login was asked of the
    /// machine.
    @Test func aKeyThatMayNotSignIsSaidAsThatAndNoLoginIsAsked() async throws {
        let nobody = LAContext()

        nobody.interactionNotAllowed = true

        let access = try #require(
            SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence], nil)
        )

        let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: access, authenticationContext: nobody)
        let signer = SSHSigner(secureEnclave: key)
        let server = try await TestServer(login: .takes([signer.publicKey]))

        do {
            let link = try await SSHConnector().link(to: server.server(hostKey: server.hostKey), as: signer, limits: .short)

            link.close()
            Issue.record("a key that may not sign logged in")
        } catch {
            #expect(error == .keyCannotSign)
        }

        #expect(server.users.isEmpty)
        #expect(await eventually { server.connections == 0 })

        await server.stop()
    }
}
#endif
