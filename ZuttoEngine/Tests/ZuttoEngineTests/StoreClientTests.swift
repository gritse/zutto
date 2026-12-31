//
//  StoreClientTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// What the app says of itself through a whole store: over the connection to a machine's agent,
/// again as time passes, and as the app is left.
@MainActor
@Suite(.timeLimit(.minutes(2)))
struct StoreClientTests {
    private let bench = Bench()

    private static let host = "workshop.example"

    private var said: [CatalogClient] {
        bench.agents[Self.host].asked.filter { $0.ask == CatalogRequest.clientWord }.compactMap(\.client)
    }

    /// Whether each said that the app is in front.
    private var fronts: [Bool] {
        said.map { $0.facts["front"] == .flag(true) }
    }

    private func connected() async throws -> (store: ZuttoStore, machine: Machine) {
        bench.tellsOfItself = true

        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))

        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)

        let machine = try #require(store.machine(id))

        #expect(await eventually { machine.standing == .connected && said.count == 1 })

        return (store, machine)
    }

    /// A second at a time, with room for what waits on it: a longer step would be taken for a
    /// sleep, after which a connection is looked at.
    private func pass(seconds: Int) async {
        for _ in 0 ..< seconds {
            bench.timing.elapse(.seconds(1))

            for _ in 0 ..< 20 {
                await Task.yield()
            }
        }
    }

    /// The app that says it is this phone's, by the id the keychain keeps.
    @Test func anAgentHearsOfThisPhoneAsItAnswers() async throws {
        _ = try await connected()

        #expect(said == [CatalogClient(app: Bench.id(1).uuidString, kind: "iphone", facts: ["front": .flag(true)])])
    }

    @Test func itIsSaidEveryTwentySecondsWhileTheAppIsInFront() async throws {
        let (store, _) = try await connected()

        for count in 2 ... 4 {
            #expect(await eventually { bench.timing.waits.count { $0 == PushClient.step } == count - 1 })
            await pass(seconds: 19)
            #expect(said.count == count - 1)
            await pass(seconds: 1)
            #expect(await eventually { said.count == count })
        }

        store.resignedActive()
        #expect(await eventually { fronts == [true, true, true, true, false] })

        await pass(seconds: 40)
        store.becameActive()
        #expect(await eventually { fronts.last == true })
        #expect(said.count == 6)
    }

    /// The word is on its way before the connection is let go of, also when the system says
    /// nothing before the background.
    @Test(arguments: [true, false])
    func theLastWordLeavesBeforeTheConnectionGoes(isToldFirst: Bool) async throws {
        let (store, _) = try await connected()

        if isToldFirst {
            store.resignedActive()
        }

        store.enteredBackground()
        #expect(await eventually { fronts == [true, false] })
        #expect(await eventually { !bench.background.isHeld })
        #expect(bench.ssh.open == 0)
        #expect(said.count == 2)
    }

    /// An agent from before does not know the word, and the connection goes on.
    @Test func anAgentThatDoesNotKnowTheWordIsNotToldAgain() async throws {
        bench.agents[Self.host].statusOfClients = SessionExitStatus.usage

        let (store, machine) = try await connected()

        #expect(await eventually { store.state.push.client.said[machine.id]?.isRefused == true })
        await pass(seconds: 21)
        store.resignedActive()
        store.becameActive()
        #expect(machine.standing == .connected)
        #expect(said.count == 1)
        #expect(store.failedChanges == nil)
    }

    /// A store of made-up machines, as the demo.
    @Test func aMadeUpStoreIsSilent() {
        #expect(ZuttoStore.demo().state.push.client.isSilent)
        #expect(ZuttoStore.preview().state.push.client.isSilent)
    }
}
