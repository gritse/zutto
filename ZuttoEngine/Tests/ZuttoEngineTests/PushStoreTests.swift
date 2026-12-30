//
//  PushStoreTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
@testable import ZuttoPush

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
        #expect(bench.keychain.items[.waiting] == nil)
        #expect(bench.notifications.numbers.isEmpty)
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
        #expect(store.state.push.server.request == nil)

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
        #expect(await eventually { bench.timing.waits.contains(.seconds(5)) && store.state.push.server.pause != nil })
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
        #expect(await eventually { store.state.push.server.pause != nil })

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

    /// The number on the icon is what the lists say of the machines that are connected, and the
    /// last message of the others. Two names of one computer count once.
    @Test func theIconSaysHowManyTabsNeedThePerson() async throws {
        let store = try await on()
        let phones = try #require(shared?.machines.map(\.phone))
        var waiting = PushWaiting()

        #expect(await eventually { bench.notifications.numbers.last == 0 })

        // Messages came while the app was closed.
        waiting.take([phones[0]: 3, phones[1]: 1], among: phones, now: Int(bench.today.timeIntervalSince1970 * 1_000))
        bench.keychain.items[.waiting] = waiting.bytes
        store.enteredBackground()
        store.becameActive()
        #expect(await eventually { bench.notifications.numbers.last == 4 })

        // The first machine's list says that one waits there.
        store.send(.push(.counted([Golden.records[0].id: 1])))
        #expect(await eventually { bench.notifications.numbers.last == 2 })
        #expect(PushWaiting(reading: bench.keychain.items[.waiting]).sum(among: phones) == 2)

        store.remove(Golden.records[1].id)
        #expect(await eventually { bench.notifications.numbers.last == 1 })

        // A day later nobody heard of the other one either.
        bench.today += 86_400
        store.enteredBackground()
        store.becameActive()
        #expect(await eventually { bench.notifications.numbers.last == 0 })

        store.turnNotifications(on: false)
        #expect(await eventually { PushWaiting(reading: bench.keychain.items[.waiting]) == PushWaiting() })
        #expect(bench.notifications.numbers.last == 0)
    }

    /// A keychain that hands nothing out says nothing of the machines the app does not see.
    @Test func aNumberThatIsNotKnownStays() async throws {
        let store = try await on()

        await store.whenTheKeychainIsQuiet()

        let count = bench.notifications.numbers.count

        bench.keychain.isClosed = true
        store.enteredBackground()
        await store.whenTheKeychainIsQuiet()

        #expect(bench.notifications.numbers.count == count)
    }

    /// The whole way over a played connection: an agent that takes it, one from before there was
    /// that, whose list goes on, and the message the person asks for.
    @Test func agentsAreToldOverTheirConnections() async throws {
        let bench = Bench()
        let store = await bench.store()
        let new = bench.agents["new.example"]
        let old = bench.agents["old.example"]

        new.answersPhones = { .push(id: $0.id, CatalogPushReport(last: $0.ask == "push_test" ? CatalogPushReport.Last(at: 1, result: "sent") : nil), revision: 1) }

        let one = try #require(store.addAndSave(.sample("New", host: "new.example")))
        let two = try #require(store.addAndSave(.sample("Old", host: "old.example")))

        #expect(await eventually { bench.ssh.held == 2 })
        bench.ssh.answer(.loggedIn)
        bench.ssh.answer(.loggedIn)
        #expect(await eventually { [one, two].allSatisfy { store.machine($0)?.standing == .connected } })
        #expect((new.asked + old.asked).allSatisfy { $0.push == nil })

        store.turnNotifications(on: true)
        #expect(await eventually { store.notifications.machines.map(\.state) == [.on, .tooOld] })
        #expect(new.asked.last?.push?.name == "Test iPhone")

        store.testNotifications(from: one)
        #expect(await eventually { store.notifications.machines.first?.test == .sent })

        // The answers troubled neither connection.
        #expect([one, two].allSatisfy { store.machine($0)?.standing == .connected })
        #expect(bench.ssh.asked.count == 2)

        store.turnNotifications(on: false)
        #expect(await eventually { new.asked.last?.ask == "push_unsubscribe" })
    }

    /// The message the person asked for is told by its content, and by none that does not open.
    @Test func aMessageThatArrivesInFrontIsShownAndKnown() async throws {
        let store = try await on()
        let machine = try #require(shared?.machines.first)
        let keys = try #require(machine.keys)

        func payload(_ kind: PushKind, for keys: PushKeys) throws -> [AnyHashable: Any] {
            let body = try PushContent(id: "x", at: 1, kind: kind).sealed(for: keys.recipient)

            return ["v": 1, "s": keys.phone.uuidString, "m": body.base64URL]
        }

        #expect(try store.arrived(notification: payload(.test, for: keys)) == .bannerWithSound)
        #expect(try store.arrived(notification: payload(.blocked, for: keys)) == .banner)
        #expect(try store.arrived(notification: payload(.test, for: PushKeys())) == .banner)
        #expect(store.arrived(notification: [:]) == .banner)
    }

    /// A made-up store has nobody to tell and nobody to ask.
    @Test func theDemoReachesNoServer() async {
        let store = ZuttoStore.demo()

        store.becameActive()
        store.send(.push(.turn(on: true)))
        await store.whenTheKeychainIsQuiet()

        #expect(store.state.push.token == nil)
        #expect(store.state.push.server.request == nil)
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
