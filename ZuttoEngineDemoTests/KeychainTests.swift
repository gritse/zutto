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

    /// The access group that an app shares with its extension, by its full name, as the
    /// app's Info.plist says it, and the app's own.
    private let sharedGroup: String
    private let ownGroup: String

    init() throws {
        sharedGroup = try #require(Bundle.main.object(forInfoDictionaryKey: "ZuttoPushGroup") as? String)
        ownGroup = try #require(Bundle.main.object(forInfoDictionaryKey: "ZuttoOwnGroup") as? String)
        keychain = SystemKeychain(service: service, sharedGroup: sharedGroup, ownGroup: ownGroup)

        try #require(ownGroup.hasSuffix(Bundle.main.bundleIdentifier ?? "none"))
        try #require(sharedGroup == ownGroup + ".push")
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

    // MARK: Out of the extension's reach

    /// The extension opens what strangers send. What logs in to the machines never lies
    /// where it reads.
    @Test(arguments: [KeychainItem.phoneKey, .installation])
    func whatIsTheAppsOwnLiesInTheAppsOwnGroup(item: KeychainItem) async throws {
        #expect(await keychain.write(Data("new".utf8), as: item))
        #expect(attributes(of: item)?[kSecAttrAccessGroup as String] as? String == ownGroup)

        // Replaced, it stays there.
        #expect(await keychain.write(Data("newer".utf8), as: item))
        #expect(attributes(of: item)?[kSecAttrAccessGroup as String] as? String == ownGroup)

        // Whoever is in the shared group alone finds nothing.
        #expect(count(of: item, in: sharedGroup) == 0)
        #expect(count(of: item, in: ownGroup) == 1)
    }

    /// An app from before there were two groups had its identifier's alone, named none, and so
    /// wrote its items into it.
    @Test(arguments: [KeychainItem.phoneKey, .installation])
    func anItemFromBeforeIsStillFoundAndReplacedWhereItIs(item: KeychainItem) async {
        let status = SecItemAdd([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: item.rawValue,
            kSecAttrAccessGroup: ownGroup,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecUseDataProtectionKeychain: true,
            kSecValueData: Data("from before".utf8),
        ] as CFDictionary, nil)

        #expect(status == errSecSuccess)
        #expect(await keychain.read(item) == .found(Data("from before".utf8)))
        #expect(await keychain.write(Data("new".utf8), as: item))
        #expect(await keychain.read(item) == .found(Data("new".utf8)))
        #expect(count(of: item, in: ownGroup) == 1)
        #expect(count(of: item, in: sharedGroup) == 0)
    }

    /// The name the app says were not the group it is signed for, or it said none: the key it
    /// has is found all the same, and where there is none nobody hears that one is to be made.
    @Test(arguments: [KeychainItem.phoneKey, .installation], [nil, "ABCDE12345.somebody.else"])
    func aWrongNameLosesNoKey(item: KeychainItem, wrong: String?) async {
        let misled = SystemKeychain(service: service, sharedGroup: sharedGroup, ownGroup: wrong)

        #expect(await misled.read(item) == .closed)
        #expect(await !misled.write(Data("another".utf8), as: item))

        #expect(await keychain.write(Data("kept".utf8), as: item))
        #expect(await misled.read(item) == .found(Data("kept".utf8)))
    }

    /// Messages come to a locked phone, once it was unlocked since it started.
    @Test(arguments: [KeychainItem.push, .waiting])
    func whatTheExtensionNeedsLiesInTheSharedGroupAndIsReadableWhileLocked(item: KeychainItem) async throws {
        #expect(await keychain.read(item) == .missing)
        #expect(await keychain.write(Data("keys".utf8), as: item))
        #expect(await keychain.read(item) == .found(Data("keys".utf8)))

        let attributes = try #require(attributes(of: item))

        #expect(attributes[kSecAttrAccessGroup as String] as? String == sharedGroup)
        #expect(attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        #expect(attributes[kSecAttrSynchronizable as String] as? Bool != true)
        #expect(count(of: item, in: ownGroup) == 0)
    }

    /// An app that does not say a group has nothing land elsewhere instead.
    @Test(arguments: KeychainItem.allCases)
    func withoutItsGroupAnItemIsNotKept(item: KeychainItem) async {
        let alone = SystemKeychain(service: service)

        #expect(await !alone.write(Data("keys".utf8), as: item))
        #expect(await alone.read(item) == .closed)
        #expect(attributes(of: item) == nil)
    }

    private func count(of item: KeychainItem, in group: String) -> Int {
        var found: CFTypeRef?

        SecItemCopyMatching([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: item.rawValue,
            kSecAttrAccessGroup: group,
            kSecUseDataProtectionKeychain: true,
            kSecReturnAttributes: true,
            kSecMatchLimit: kSecMatchLimitAll,
        ] as CFDictionary, &found)

        return (found as? [[String: Any]])?.count ?? 0
    }

    // MARK: This phone's key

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
