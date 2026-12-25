//
//  StoppedFollowerTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Whoever follows a machine's agent and is stopped, as when the machine goes or is
/// saved as another one: nothing of the machine it followed reaches the app any more,
/// and nothing is run on the way to it for a try that was given up. An app may
/// follow another machine under the same name by then, which would take what
/// arrives for that machine's.
@MainActor
struct StoppedFollowerTests {
    private static let work = CatalogMachine.machine("Work")
    private static let hello = Array(LinkSSH.agentHello().utf8) + [UInt8(ascii: "\n")]

    private static func isTold(_ action: CatalogAction) -> Bool {
        switch action {
        case .told, .replied: true
        default: false
        }
    }

    private static func isConnected(_ action: CatalogAction) -> Bool {
        if case .connected = action {
            true
        } else {
            false
        }
    }

    /// A handler is stopped while its connection still holds lines the agent sent
    /// and nobody took yet: none of them is handed on.
    @Test func aStoppedHandlerHandsOnNothingItsConnectionStillHeld() async {
        let handlers = CatalogHandlers(agent: nil, build: .tests, timing: FakeRetryTiming())
        let channel = FakeAgentChannel(catalog: Catalog(id: "C", workspaces: [CatalogWorkspace(id: "W", number: 1)]))
        var reported: [CatalogAction] = []

        handlers.onAction = { reported.append($0) }
        handlers.execute(.connect(Self.work)) { channel }

        await waitUntil { reported.contains(where: Self.isConnected) }

        // The agent answers at once, with its catalog and its reply: both are in the connection, not taken yet.
        handlers.execute(.send(Self.work, .subscribe(id: 1, since: 0))) { channel }

        #expect(!reported.contains(where: Self.isTold))

        handlers.execute(.disconnect(Self.work)) { channel }

        for _ in 0..<50 {
            await Task.yield()
        }

        #expect(!reported.contains(where: Self.isTold))
        #expect(!handlers.isKept("Work"))
    }

    /// The same handler, not stopped, hands them on: the test above would say
    /// nothing if it did not.
    @Test func aHandlerThatFollowsHandsThemOn() async {
        let handlers = CatalogHandlers(agent: nil, build: .tests, timing: FakeRetryTiming())
        let channel = FakeAgentChannel(catalog: Catalog(id: "C", workspaces: [CatalogWorkspace(id: "W", number: 1)]))
        var reported: [CatalogAction] = []

        handlers.onAction = { reported.append($0) }
        handlers.execute(.connect(Self.work)) { channel }

        await waitUntil { reported.contains(where: Self.isConnected) }

        handlers.execute(.send(Self.work, .subscribe(id: 1, since: 0))) { channel }

        #expect(!reported.contains(where: Self.isTold))

        await waitUntil { reported.filter(Self.isTold).count == 2 }

        #expect(reported.filter(Self.isTold).count == 2)

        handlers.execute(.disconnect(Self.work)) { channel }
    }

    /// Whoever asked for the channel is stopped while the way to the machine is
    /// still being made: once the way is there, the agent's program is not run for
    /// them. A try that began meanwhile waits for the same way, and runs it once.
    @Test func aConnectThatWasGivenUpRunsNoProgram() async throws {
        let machine = FakeMachineConnection()
        let (opening, open) = AsyncStream.makeStream(of: Void.self)

        machine.onRun = { program, _ in
            program.peer.send(Self.hello)
        }

        machine.beforeOpening = {
            for await _ in opening {
                return
            }
        }

        let channel = RemoteAgentChannel(name: "Work", kind: .mac, connection: machine, build: .tests, helloLimit: .seconds(20), endLimit: .seconds(20))

        let given = Task { () -> CatalogTrouble? in
            do throws(CatalogTrouble) {
                _ = try await channel.connect()

                return nil
            } catch {
                return error
            }
        }

        await waitUntil { machine.calls == [.whenOpen] }

        given.cancel()
        open.finish()

        #expect(await given.value == .connectionEnded)
        #expect(machine.calls == [.whenOpen])
        #expect(machine.programs.isEmpty)

        // Nobody stopped the next one: it runs the program, as ever.
        _ = try await channel.connect()

        #expect(machine.calls == [.whenOpen, .whenOpen, .run(.connect(on: .mac, of: .tests))])
        #expect(machine.programs.count == 1)

        channel.disconnect()
    }
}
