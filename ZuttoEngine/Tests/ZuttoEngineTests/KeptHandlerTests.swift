//
//  KeptHandlerTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoSSH

/// What the handler does with files and the keychain, and what it reports of them.
@MainActor
struct KeptHandlerTests {
    private let bench: Bench
    private let handler: KeptHandler
    private let told = Told()

    /// The actions the handler reported, in order.
    private final class Told {
        var actions: [MachinesAction] = []
    }

    init() {
        self.init(files: [:], keychain: [:])
    }

    private init(files: [KeptFile: Data], keychain: [KeychainItem: Data], deviceName: String? = nil, timeZone: TimeZone = .gmt) {
        let bench = Bench(files: files, keychain: keychain)
        let services = bench.services

        self.bench = bench

        handler = KeptHandler(
            files: services.files,
            keychain: services.keychain,
            keys: services.keys,
            makeID: services.makeID,
            today: services.today,
            timeZone: timeZone,
            deviceName: deviceName ?? services.deviceName
        )

        handler.onAction = { [told] in told.actions.append($0) }
    }

    private func bytes(_ text: String) -> Data {
        Data(text.utf8)
    }

    /// Has the handler carry out effects, and waits for the keychain's answers.
    private func execute(_ effects: MachinesEffect...) async {
        for effect in effects {
            handler.execute(effect)
        }

        await handler.whenQuiet()
    }

    // MARK: Reading the files

    @Test func filesThatAreNotThereAreMissing() {
        handler.execute(.readFiles)

        #expect(told.actions == [.filesRead(machines: .missing, hosts: .missing)])
    }

    @Test func theGoldenFilesAreRead() {
        let kept = Self(files: [.machines: Golden.machines, .knownHosts: Golden.knownHosts], keychain: [:])

        kept.handler.execute(.readFiles)

        #expect(kept.told.actions == [.filesRead(machines: .found(Golden.records), hosts: .found(Golden.hosts))])
    }

    @Test func aNewerABrokenAndAClosedFileAreToldApart() {
        let newer = Self(files: [.machines: bytes(#"{"format":2,"machines":7}"#)], keychain: [:])
        let broken = Self(files: [.knownHosts: bytes("{")], keychain: [:])
        let foreign = Self(files: [.knownHosts: bytes(#"{"format":1,"hosts":[{"host":"h","key":"no key","port":22}]}"#)], keychain: [:])
        let closed = Self(files: [.machines: Golden.machines], keychain: [:])

        closed.bench.files.closed = [.machines]

        for kept in [newer, broken, foreign, closed] {
            kept.handler.execute(.readFiles)
        }

        #expect(newer.told.actions == [.filesRead(machines: .unreadable(isFromANewerApp: true), hosts: .missing)])
        #expect(broken.told.actions == [.filesRead(machines: .missing, hosts: .unreadable(isFromANewerApp: false))])
        #expect(foreign.told.actions == [.filesRead(machines: .missing, hosts: .unreadable(isFromANewerApp: false))])
        #expect(closed.told.actions == [.filesRead(machines: .closed, hosts: .missing)])
    }

    // MARK: Writing the files

    @Test func aFileIsWrittenAsTheGoldenOneBeforeTheHandlerReturns() {
        handler.execute(.write(.machines(Golden.records)))
        handler.execute(.write(.knownHosts(Golden.hosts)))

        #expect(told.actions == [.wrote(.machines, succeeded: true), .wrote(.knownHosts, succeeded: true)])
        #expect(bench.files.files == [.machines: Golden.machines, .knownHosts: Golden.knownHosts])
    }

    @Test func aWriteThatFailsIsSaidAndLeavesTheFileAsItWas() {
        let kept = Self(files: [.machines: Golden.machines], keychain: [:])

        kept.bench.files.failsToWrite = true
        kept.handler.execute(.write(.machines([])))

        #expect(kept.told.actions == [.wrote(.machines, succeeded: false)])
        #expect(kept.bench.files.files == [.machines: Golden.machines])
    }

    // MARK: Setting aside

    @Test func whatIsSetAsideIsKeptAndBothFilesAreReadAgain() {
        let broken = bytes("{")
        let kept = Self(files: [.machines: broken, .knownHosts: Golden.knownHosts], keychain: [:])

        kept.handler.execute(.setAside([.machines]))

        #expect(kept.told.actions == [.filesRead(machines: .missing, hosts: .found(Golden.hosts))])
        #expect(kept.bench.files.setAside.map(\.file) == [.machines])
        #expect(kept.bench.files.setAside.map(\.data) == [broken])
        #expect(kept.bench.files.files == [.knownHosts: Golden.knownHosts])
    }

    @Test func aFileThatCannotBeSetAsideStaysUnread() {
        let kept = Self(files: [.machines: bytes("{")], keychain: [:])

        kept.bench.files.failsToSetAside = true
        kept.handler.execute(.setAside([.machines]))

        #expect(kept.told.actions == [.filesRead(machines: .unreadable(isFromANewerApp: false), hosts: .missing)])
        #expect(kept.bench.files.files == [.machines: bytes("{")])
    }

    // MARK: The key

    @Test func theKeychainAnswersLaterAndInTheOrderItWasAsked() async {
        handler.execute(.readKey)
        handler.execute(.makeKey)
        handler.execute(.readInstallation)

        // Nothing of the keychain is answered inside `execute`.
        #expect(told.actions.isEmpty)

        await handler.whenQuiet()

        guard told.actions.count == 3, case .keyMade(.found) = told.actions[1] else {
            Issue.record("\(told.actions)")

            return
        }

        #expect(told.actions[0] == .keyRead(.missing))
        #expect(told.actions[2] == .installationRead(.missing))
    }

    @Test func aKeychainWithoutAKeySaysItIsMissingAndMakesNone() async {
        await execute(.readKey)

        #expect(told.actions == [.keyRead(.missing)])
        #expect(bench.keys.made == 0)
        #expect(handler.signer == nil)
    }

    @Test func aKeychainThatIsClosedIsNotOneWithoutAKey() async {
        let kept = Self(files: [:], keychain: [.phoneKey: Golden.phoneKey])

        kept.bench.keychain.isClosed = true
        await kept.execute(.readKey)

        #expect(kept.told.actions == [.keyRead(.closed)])
        #expect(kept.bench.keys.made == 0)
        #expect(kept.bench.keychain.items == [.phoneKey: Golden.phoneKey])
        #expect(kept.handler.signer == nil)

        // Once the phone is unlocked the key that was there all along is read.
        kept.bench.keychain.isClosed = false
        await kept.execute(.readKey)

        #expect(kept.told.actions.last == .keyRead(.found(Golden.keyLine)))
        #expect(kept.bench.keys.made == 0)
    }

    @Test func aKeyThatIsThereLogsIn() async throws {
        let kept = Self(files: [:], keychain: [.phoneKey: Golden.phoneKey])

        await kept.execute(.readKey)

        let signer = try #require(kept.handler.signer)

        #expect(kept.told.actions == [.keyRead(.found(Golden.keyLine))])
        #expect(Golden.keyLine.hasPrefix(signer.publicKey + " "))
    }

    @Test(arguments: [
        "not JSON",
        #"{"format":2,"key":"AQID","kind":"software","public":"x"}"#,
        #"{"format":1,"key":"AQID","kind":"software","public":"ecdsa-sha2-nistp256 AAAA x"}"#,
        #"{"format":1,"key":"Y+oIIUrz/IPA7V2OUPQWo/2tBVIqmnrqIGNMkx6X1eE=","kind":"another","public":"x"}"#,
        #"{"format":1,"key":"Y+oIIUrz/IPA7V2OUPQWo/2tBVIqmnrqIGNMkx6X1eE=","kind":"secure-enclave","public":"x"}"#,
        #"{"format":1,"key":"Y+oIIUrz/IPA7V2OUPQWo/2tBVIqmnrqIGNMkx6X1eE=","kind":"software","public":"ecdsa-sha2-nistp256 AAAA another key's line"}"#,
    ])
    func whatIsKeptAndIsNoKeyOfThisPhonesIsUnusableAndLeftThere(item: String) async {
        let kept = Self(files: [:], keychain: [.phoneKey: bytes(item)])

        await kept.execute(.readKey)

        #expect(kept.told.actions == [.keyRead(.unreadable(isFromANewerApp: false))])
        #expect(kept.bench.keychain.items == [.phoneKey: bytes(item)])
        #expect(kept.handler.signer == nil)
    }

    @Test func aNewKeyIsKeptNamedAfterThePhoneAndTheDayAndLogsIn() async throws {
        await execute(.makeKey)

        guard case .keyMade(.found(let line)) = told.actions.first else {
            Issue.record("no key was made: \(told.actions)")

            return
        }

        let signer = try #require(handler.signer)
        let item = try #require(bench.keychain.items[.phoneKey])

        #expect(line == signer.publicKey + " Zutto on Test iPhone, 2026-12-24")
        #expect(KeptFormat.reading(item, as: KeptKey.self).found?.public == line)
        #expect(KeptFormat.reading(item, as: KeptKey.self).found?.kind == .software)

        // The next launch reads the same key.
        told.actions = []
        await execute(.readKey)

        #expect(told.actions == [.keyRead(.found(line))])
        #expect(handler.signer?.publicKey == signer.publicKey)
    }

    @Test func aKeyThatCannotBeMadeOrKeptNowIsNotOneThatNeverCanBe() async {
        let never = Self(files: [:], keychain: [:])
        let notNow = Self(files: [:], keychain: [:])
        let unkept = Self(files: [:], keychain: [.phoneKey: Golden.phoneKey])

        never.bench.keys.makes = .never
        await never.execute(.makeKey)
        notNow.bench.keys.makes = .notNow
        await notNow.execute(.makeKey)
        unkept.bench.keychain.failsToWrite = true
        await unkept.execute(.readKey, .makeKey)

        #expect(never.told.actions == [.keyMade(.unreadable(isFromANewerApp: false))])
        #expect(notNow.told.actions == [.keyMade(.closed)])
        #expect(never.bench.keychain.items.isEmpty)
        #expect(notNow.bench.keychain.items.isEmpty)
        #expect(unkept.told.actions == [.keyRead(.found(Golden.keyLine)), .keyMade(.closed)])
        #expect(unkept.bench.keychain.items == [.phoneKey: Golden.phoneKey])

        // The key before is still kept, and is not used until it is read again.
        #expect(unkept.handler.signer == nil)

        await unkept.execute(.readKey)

        #expect(unkept.told.actions.last == .keyRead(.found(Golden.keyLine)))
        #expect(unkept.handler.signer != nil)
    }

    @Test func aPhonesNameIsOneLineOfAKeysComment() async {
        let kept = Self(files: [:], keychain: [:], deviceName: "Zoë’s\niPhone\u{7}\u{200B} 🐢 " + String(repeating: "x", count: 100))

        await kept.execute(.makeKey)

        guard case .keyMade(.found(let line)) = kept.told.actions.first else {
            Issue.record("no key was made: \(kept.told.actions)")

            return
        }

        let comment = line.split(separator: " ", maxSplits: 2).last.map(String.init)

        #expect(comment == "Zutto on Zoë’siPhone 🐢 " + String(repeating: "x", count: 50) + ", 2026-12-24")
    }

    @Test func aKeyIsNamedAfterThePhonesOwnDay() async throws {
        // Midnight in Greenwich is the day before in New York and the same day in Tokyo.
        for (zone, day) in [("America/New_York", "2026-12-23"), ("Asia/Tokyo", "2026-12-24")] {
            let kept = Self(files: [:], keychain: [:], timeZone: try #require(TimeZone(identifier: zone)))

            await kept.execute(.makeKey)

            guard case .keyMade(.found(let line)) = kept.told.actions.first else {
                Issue.record("no key was made: \(kept.told.actions)")

                return
            }

            #expect(line.hasSuffix(" Zutto on Test iPhone, " + day), "\(zone)")
        }
    }

    @Test func aHandlerThatIsStoppedDoesNothingThatWaitedForTheKeychainAndReportsNothing() async {
        handler.execute(.readKey)
        handler.execute(.makeKey)
        handler.execute(.readInstallation)
        handler.execute(.makeInstallation)
        handler.stop()

        try? await Task.sleep(for: .milliseconds(50))

        #expect(told.actions.isEmpty)
        #expect(bench.keys.made == 0)
        #expect(bench.keychain.items.isEmpty)
    }

    // MARK: The installation's id

    @Test func theInstallationsIdIsMadeOnceAndReadFromThenOn() async {
        await execute(.readInstallation, .makeInstallation, .readInstallation)

        let id = Bench.id(1).uuidString

        #expect(told.actions == [.installationRead(.missing), .installationMade(id), .installationRead(.found(id))])
        #expect(bench.keychain.items[.installation] == bytes(#"{"format":1,"id":""# + id + "\"}\n"))
    }

    @Test func anInstallationsIdThatIsNotHandedOutIsNotMadeAnew() async {
        let kept = Self(files: [:], keychain: [.installation: Golden.installation])

        kept.bench.keychain.isClosed = true
        await kept.execute(.readInstallation)
        kept.bench.keychain.isClosed = false
        await kept.execute(.readInstallation)

        #expect(kept.told.actions == [.installationRead(.closed), .installationRead(.found(Golden.installationID))])
    }

    @Test func anInstallationsIdThatCannotBeKeptIsNone() async {
        bench.keychain.failsToWrite = true
        await execute(.makeInstallation)

        #expect(told.actions == [.installationMade(nil)])
    }
}
