//
//  PushStoreTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoPush

/// Telling the phone of its machines through a whole store: what lands in the file, in the
/// keychain and at the server, and how long it waits.
@MainActor
struct PushStoreTests {
    private let bench = Bench(files: [.machines: Golden.machines])

    private var kept: PushFile? {
        bench.files.push.flatMap { KeptFormat.reading($0, as: PushFile.self).found }
    }

    private var shared: PushShared? {
        bench.keychain.items[.push].flatMap(PushShared.init(reading:))
    }

    /// A store whose server knows the phone.
    private func on() async throws -> ZuttoStore {
        let store = await bench.store()

        store.send(.push(.turn(on: true)))
        try #require(await eventually { kept?.registered != nil })

        return store
    }

    /// The store as it is: nobody is asked for anything, and nothing is written or sent.
    @Test func nothingHappensAsLongAsNobodyTurnsItOn() async {
        let store = await bench.store()

        store.enteredBackground()
        store.becameActive()
        bench.network.change()
        await store.whenTheKeychainIsQuiet()

        #expect(bench.notifications.asked == 0)
        #expect(bench.notifications.looked == 0)
        #expect(bench.notifications.tokensAsked == 0)
        #expect(bench.pushServer.requests.isEmpty)
        #expect(bench.files.push == nil)
        #expect(bench.keychain.items[.push] == nil)
    }

    @Test func turnedOnEverythingIsKeptAndTheServerTold() async throws {
        let store = try await on()

        #expect(bench.notifications.asked == 1)
        #expect(bench.notifications.tokensAsked == 1)
        #expect(shared?.machines.map(\.machine) == Golden.records.map(\.id.rawValue))
        #expect(shared?.machines.map(\.name) == Golden.records.map(\.name))
        #expect(kept?.on == true)
        #expect(kept?.registered?.at == 1_798_070_400_000)

        guard case .register(let registration, let device) = bench.pushServer.requests.first else {
            Issue.record("the server was not told")

            return
        }

        #expect(registration.target == "ab01")
        #expect(device == shared?.device)
        #expect(bench.pushServer.requests.count == 1)
        #expect(store.state.push.request == nil)

        // The next run finds all of it, and has nothing to say.
        let next = await bench.store()

        #expect(await eventually { bench.notifications.tokensAsked == 2 })
        #expect(next.state.push.shared == shared)
        #expect(bench.pushServer.requests.count == 1)
    }

    @Test func turnedOffAllOfItGoes() async throws {
        let store = try await on()

        store.send(.push(.turn(on: false)))

        #expect(kept == PushFile())
        #expect(bench.notifications.tokensGivenUp == 1)
        #expect(bench.notifications.takenAway == 1)
        #expect(await eventually { shared == PushShared() })
        #expect(bench.pushServer.requests.count == 2)
    }

    @Test func withoutAnAnswerItIsTriedAgainByTheEnginesTime() async throws {
        bench.pushServer.answers = [.noAnswer]

        let store = await bench.store()

        store.send(.push(.turn(on: true)))
        #expect(await eventually { bench.timing.waits.contains(.seconds(5)) && store.state.push.pause != nil })
        #expect(bench.pushServer.requests.count == 1)

        bench.timing.elapse(.seconds(5))
        #expect(await eventually { kept?.registered != nil })
        #expect(bench.pushServer.requests.count == 2)
    }

    @Test func aRegistrationIsEndedAgainAMinuteLater() async throws {
        bench.pushServer.answers = [.noAnswer]
        bench.pushServer.isHeld = true

        let store = await bench.store()

        store.send(.push(.turn(on: true)))
        #expect(await eventually { bench.pushServer.requests.count == 1 })

        store.send(.push(.turn(on: false)))
        bench.pushServer.isHeld = false
        #expect(await eventually { store.state.push.pause != nil })

        bench.network.change()
        #expect(await eventually { bench.timing.waits.contains(.seconds(60)) })
        #expect(bench.pushServer.requests.count == 2)

        bench.timing.elapse(.seconds(60))
        #expect(await eventually { shared == PushShared() })
        #expect(bench.pushServer.requests.count == 3)
    }

    /// A keychain that keeps nothing: the phone is told nothing, and the file does not say
    /// that it is.
    @Test func whatCannotBeKeptIsNotOn() async {
        let store = await bench.store()

        bench.keychain.failsToWrite = true
        store.send(.push(.turn(on: true)))
        await store.whenTheKeychainIsQuiet()

        #expect(store.state.push.keys.hasFailed)
        #expect(bench.files.push == nil)
        #expect(bench.pushServer.requests.isEmpty)
    }

    /// A made-up store has nobody to tell and nobody to ask.
    @Test func theDemoReachesNoServer() async {
        let store = ZuttoStore.demo()

        store.becameActive()
        store.send(.push(.turn(on: true)))
        await store.whenTheKeychainIsQuiet()

        #expect(store.state.push.token == nil)
        #expect(store.state.push.request == nil)
    }

    /// The folder on the phone keeps it as every file, in no backup.
    @Test func theFolderKeepsTheFile() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ZuttoPush-\(UUID().uuidString)")
        let files = KeptFolder(folder: folder)

        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        #expect(try files.readPush() == nil)
        try files.writePush(Golden.push)
        #expect(try files.readPush() == Golden.push)
        #expect(try Data(contentsOf: folder.appending(path: "push.json")) == Golden.push)
        #expect(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }
}
