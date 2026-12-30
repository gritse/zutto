//
//  RealNotificationsTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// Zutto's own agent told to tell this phone what happens there, over a real connection. The push server
/// it is told of is one on this Mac where nothing listens, so nothing leaves the Mac and no message is
/// ever sent; what the server and Apple do is played.
///
/// They run with the program that `RealAgentTests` runs with.
@MainActor
@Suite(.serialized, .enabled(if: RealAgent.program != nil, "ZUTTO_ENGINE_AGENT names no zutto-session to test against"), .timeLimit(.minutes(3)))
struct RealNotificationsTests {
    /// The agent takes what it is told, says how the message it is asked for went, and still knows on the
    /// next connection. The list on that connection goes on throughout.
    @Test func anAgentTakesThePhoneAndSaysHowItsMessagesGo() async throws {
        let made = try await RealAgent()
        let store = made.store

        try await made.connect()

        store.turnNotifications(on: true)
        #expect(await made.eventually { store.notifications.machines.map(\.state) == [.on] })
        #expect(store.notifications.problem == nil)

        // It tries for real, and nothing answers.
        store.testNotifications(from: made.machine.id)
        #expect(store.notifications.machines.first?.test == .sending)
        #expect(await made.eventually(within: .seconds(40)) { store.notifications.machines.first?.test == .notSent(said: nil) })

        // What else the person wants is taken on the same connection.
        store.notify(ofFailed: true, ofFinished: false)
        #expect(await made.eventually { store.notifications.machines.map(\.state) == [.serverNotReached] })
        #expect(made.machine.standing == .connected)
        #expect(made.sshd.logins == 1)

        store.turnNotifications(on: false)
        #expect(await made.eventually { store.state.push.agents.isEmpty })
        #expect(made.notifications.numbers.last == 0)
        #expect(made.machine.standing == .connected)

        await made.end()
    }

    /// The tab on the machine reports that it needs the person: the icon says so.
    @Test func theIconSaysThatATabOnTheMachineNeedsThePerson() async throws {
        let made = try await RealAgent()

        try await made.connect()
        made.store.turnNotifications(on: true)

        let other = try await made.anotherZutto()
        let workspace = UUID().uuidString

        other.channel.send(.create(id: 1, CatalogWorkspace(id: workspace, number: 1, name: "Work", icon: "hammer", color: "blue")))
        other.channel.send(.create(id: 2, session: UUID().uuidString, in: workspace, name: "build"))

        #expect(await made.eventually { made.notifications.numbers.last == 1 })

        other.channel.disconnect()
        await made.end()
    }
}
#endif
