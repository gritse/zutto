//
//  KeychainTests.swift
//  ZuttoEngineDemoTests
//

// The engine's key is CryptoKit's, which a test that holds one links by naming it.
import CryptoKit
import Foundation
import Security
import Testing
@testable import ZuttoEngine

/// The system's keychain and the phone's own keys, in the test app: only an app has a
/// keychain, so these are no tests of the package's own. In the Simulator there is no
/// Secure Enclave, and the key is the software key that is compiled for it alone. The
/// items are kept under a name of the test's own and removed again.
@MainActor
final class KeychainTests {
    private let service = "ZuttoEngineDemoTests-\(UUID().uuidString)"
    private let keychain: SystemKeychain

    init() {
        keychain = SystemKeychain(service: service)
    }

    deinit {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecUseDataProtectionKeychain: true] as CFDictionary)
    }

    private func attributes(of item: KeychainItem) -> [String: Any]? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: item.rawValue,
            kSecUseDataProtectionKeychain: true,
            kSecReturnAttributes: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var found: CFTypeRef?

        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess else {
            return nil
        }

        return found as? [String: Any]
    }

    @Test func anItemThatIsNotThereIsMissingAndNotClosed() async {
        #expect(await keychain.read(.phoneKey) == .missing)
        #expect(await keychain.read(.installation) == .missing)
    }

    @Test func anItemIsKeptReadAndReplacedWhole() async {
        #expect(await keychain.write(Data("first, and long".utf8), as: .phoneKey))
        #expect(await keychain.read(.phoneKey) == .found(Data("first, and long".utf8)))
        #expect(await keychain.read(.installation) == .missing)

        #expect(await keychain.write(Data("second".utf8), as: .phoneKey))
        #expect(await keychain.read(.phoneKey) == .found(Data("second".utf8)))
    }

    @Test func anItemIsUsableOnlyWhileUnlockedAndNeverLeavesThePhone() async throws {
        #expect(await keychain.write(Data("kept".utf8), as: .installation))

        let attributes = try #require(attributes(of: .installation))

        #expect(attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
        #expect(attributes[kSecAttrSynchronizable as String] as? Bool != true)
    }

    @Test func thisDevicesKeyIsOfItsKindAndNoOtherKindIsUsedInItsPlace() async throws {
        let keys = DeviceKeys()

        guard case .made(let kind, let key) = await keys.make() else {
            Issue.record("no key was made")

            return
        }

        #if targetEnvironment(simulator)
        #expect(kind == .software)
        #expect(await keys.signer(of: .secureEnclave, key: key) == nil)
        #expect(await keys.signer(of: .software, key: Data([1, 2, 3])) == nil)
        #else
        #expect(kind == .secureEnclave)
        #expect(await keys.signer(of: .software, key: Data(repeating: 7, count: 32)) == nil)
        #endif

        #expect(await keys.signer(of: kind, key: key) != nil)
    }

    @Test func aKeyThatWasMadeIsThereAtTheNextLaunch() async throws {
        let files = FakeKeptFiles()

        func handler(_ told: @escaping (MachinesAction) -> Void) -> KeptHandler {
            let handler = KeptHandler(
                files: files, keychain: keychain, keys: DeviceKeys(),
                makeID: UUID.init, today: Date.init, timeZone: .current, deviceName: "a test"
            )

            handler.onAction = told

            return handler
        }

        var actions: [MachinesAction] = []
        let first = handler { actions.append($0) }

        first.execute(.readKey)
        first.execute(.makeKey)
        await first.whenQuiet()

        guard actions.count == 2, actions[0] == .keyRead(.missing), case .keyMade(.found(let line)) = actions[1] else {
            Issue.record("no key was made: \(actions)")

            return
        }

        let second = handler { actions.append($0) }

        second.execute(.readKey)
        await second.whenQuiet()

        #expect(actions.last == .keyRead(.found(line)))
        #expect(line.hasPrefix("ecdsa-sha2-nistp256 AAAA"))
        #expect(line.contains(" Zutto on a test, "))
        #expect(first.signer != nil)
        #expect(second.signer != nil)
    }

    @Test func theInstallationsIdIsThereAtTheNextLaunch() async {
        func handler(_ told: @escaping (MachinesAction) -> Void) -> KeptHandler {
            let handler = KeptHandler(
                files: FakeKeptFiles(), keychain: keychain, keys: DeviceKeys(),
                makeID: UUID.init, today: Date.init, timeZone: .current, deviceName: "a test"
            )

            handler.onAction = told

            return handler
        }

        var actions: [MachinesAction] = []

        for effect in [MachinesEffect.readInstallation, .makeInstallation, .readInstallation] {
            let handler = handler { actions.append($0) }

            handler.execute(effect)
            await handler.whenQuiet()
        }

        guard actions.count == 3, actions[0] == .installationRead(.missing), case .installationMade(let id?) = actions[1] else {
            Issue.record("no id was made: \(actions)")

            return
        }

        #expect(UUID(uuidString: id) != nil)
        #expect(actions[2] == .installationRead(.found(id)))
    }
}
