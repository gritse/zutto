//
//  DeviceKeysTests.swift
//  ZuttoEngineTests
//

#if !targetEnvironment(simulator)
import CryptoKit
import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoSSH

/// The phone's own keys where there is no Simulator, as on an iPhone, and on the Mac
/// these tests run on: no software key is made there, and one that was kept is no
/// key. The Simulator's software key is compiled for the Simulator alone, so a build
/// in which this test compiles has none.
struct DeviceKeysTests {
    @Test func aSoftwareKeyThatWasKeptIsNoKeyOutsideTheSimulator() async {
        let key = P256.Signing.PrivateKey().rawRepresentation

        #expect(await DeviceKeys().signer(of: .software, key: key) == nil)

        // The same key is one where software keys are meant to be: in the tests' own keys.
        #expect(await MemoryKeys().signer(of: .software, key: key) != nil)
    }

    @Test func noSoftwareKeyIsMadeOutsideTheSimulator() async {
        // A Mac without a Secure Enclave, as a virtual one, makes none at all; one with it makes a key of the chip.
        switch await DeviceKeys().make() {
        case .made(let kind, _):
            #expect(kind == .secureEnclave)

        case .notNow, .never:
            break
        }
    }

    @Test func aBlockThatIsNoKeyOfTheChipIsNoKey() async {
        #expect(await DeviceKeys().signer(of: .secureEnclave, key: Data([1, 2, 3])) == nil)
    }
}
#endif
