//
//  DeviceKeys.swift
//  ZuttoEngine
//

internal import CryptoKit
internal import Foundation
internal import Security
internal import ZuttoSSH

/// The phone's own keys: P-256 in the Secure Enclave, usable only while the phone is
/// unlocked, with no question to the person at each use. What is kept of one is a
/// block only this phone's chip can use.
///
/// The Simulator has no Secure Enclave, and has a software key in its place. That is
/// compiled for the Simulator alone, so that an iPhone never falls back to it: there a
/// software key that was kept is no key.
nonisolated struct DeviceKeys: PhoneKeyMaking {
    @concurrent
    func make() async -> NewKey {
        #if targetEnvironment(simulator)
        return .made(kind: .software, key: P256.Signing.PrivateKey().rawRepresentation)
        #else
        guard SecureEnclave.isAvailable else {
            return .never
        }

        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .privateKeyUsage, nil),
              let key = try? SecureEnclave.P256.Signing.PrivateKey(compactRepresentable: false, accessControl: access) else {
            return .notNow
        }

        return .made(kind: .secureEnclave, key: key.dataRepresentation)
        #endif
    }

    @concurrent
    func signer(of kind: KeptKey.Kind, key: Data) async -> SSHSigner? {
        switch kind {
        case .secureEnclave:
            return (try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: key)).map(SSHSigner.init(secureEnclave:))

        case .software:
            #if targetEnvironment(simulator)
            return (try? P256.Signing.PrivateKey(rawRepresentation: key)).map(SSHSigner.init(p256:))
            #else
            return nil
            #endif
        }
    }
}
