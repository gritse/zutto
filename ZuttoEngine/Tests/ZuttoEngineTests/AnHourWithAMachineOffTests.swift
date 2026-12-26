//
//  AnHourWithAMachineOffTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// The host of the machine that is off, which the played network answers nothing for.
private nonisolated let offHost = "off.example"

/// What an hour with the app in front costs when one of two machines has been off
/// for days, on the played clock: the machine that is off is tried once a quarter of
/// a minute, a connection that nothing answers and no login, and the one that is
/// there is left alone by it, logged in to once and asked every five seconds whether
/// it is still there, as any connected machine is.
///
/// The clock moves five seconds at a time, the connected machine's own beat. A step
/// at which the machine that is off is due waits for its try, which is the test's
/// to know. The connected machine's question is waited for a moment and its answer
/// given one, as nothing here says when an answer was heard: on a Mac that is busy
/// a step can pass without a question, which is asked at the next, so they are
/// counted and not each expected.
@MainActor
@Suite(.timeLimit(.minutes(3)))
struct AnHourWithAMachineOffTests {
    private static let there = "there.example"
    private static let off = offHost

    private let bench: Bench

    init() {
        bench = Bench(ssh: FakeSSHConnector { server in
            server.host == offHost ? .trouble(.noAnswer) : .loggedIn
        })
    }

    /// How often a machine's SSH server was asked for a connection.
    private func asked(_ host: String) -> Int {
        bench.ssh.asked.count { $0.host == host }
    }

    /// How often the connected machine's agent was asked whether it is there.
    private var pings: Int {
        bench.agents[Self.there].agent.sent.count { $0.ask == CatalogRequest.pingWord }
    }

    @Test func theMachineThatIsOffIsTriedOnceAQuarterOfAMinuteAndTheOtherIsLeftAlone() async throws {
        let store = await bench.store()
        let thereID = try #require(store.addAndSave(.sample("There", host: Self.there)))
        let offID = try #require(store.addAndSave(.sample("Off", host: Self.off)))
        let there = try #require(store.machine(thereID))
        let off = try #require(store.machine(offID))

        func followedOff() -> MachineCatalog? {
            store.state.catalog?.machines[off.id.catalog]
        }

        let notReached = CatalogPhase.reconnecting(.notReached("noAnswer"))

        #expect(await eventually { there.standing == .connected })
        #expect(await eventually { followedOff()?.retries == 1 && followedOff()?.phase == notReached && bench.timing.waits.contains(.milliseconds(500)) })

        // When the machine that is off is tried next, by its waits: the first began
        // when its first try failed, at the start.
        var due = CatalogRetry.wait(afterTries: 0, longest: CatalogState.phonesLongestWait)
        var passed = Duration.zero

        let steps = 720
        var moments: [Int] = []

        for step in 1...steps {
            let before = asked(Self.off)
            let pingsBefore = pings

            bench.timing.elapse(.seconds(5))
            passed += .seconds(5)

            if due <= passed {
                // The wait of the one that is off was over: it was tried, once,
                // nothing answered, and it waits again, from now. A step that does
                // not come to that ends the test, as every later one would wait
                // in vain too.
                let isTried = await eventually {
                    asked(Self.off) == before + 1 && followedOff()?.retries == before + 1 && followedOff()?.phase == notReached
                }

                try #require(isTried, "the machine that is off was not tried \(passed) in")

                due = passed + CatalogRetry.wait(afterTries: before, longest: CatalogState.phonesLongestWait)
                moments.append(step * 5)
            }

            // The connected machine is asked whether it is there, and answers.
            _ = await eventually(within: .milliseconds(100)) { pings > pingsBefore }
            try await Task.sleep(for: .milliseconds(2))

            #expect(asked(Self.off) == moments.count + 1, "\(passed) in")
        }

        // The waits doubled from half a second, each begun at a step of the clock:
        // five tries within the first half minute, and then one every quarter of a
        // minute, to the end of the hour.
        #expect(moments.prefix(6) == [5, 10, 15, 20, 30, 45])
        #expect(zip(moments.dropFirst(5), moments.dropFirst(6)).allSatisfy { $1 - $0 == 15 })
        #expect(moments.last == 3600)
        #expect(moments.count == 243)
        #expect(asked(Self.off) == 1 + moments.count)

        // Nothing answered there, so no login was ever made, and it stands as it stood.
        #expect(followedOff()?.phase == notReached)

        // The machine that is there was logged in to once, and is connected still.
        #expect(asked(Self.there) == 1)
        #expect(bench.ssh.links.count == 1)
        #expect(there.standing == .connected)

        // Asked every five seconds, at a step of the clock: one whose answer before
        // was still on its way is asked at the next.
        #expect(pings <= steps)
        #expect(pings >= steps / 2, "the connected machine was asked \(pings) times")
        print("timing: an hour with a machine off: \(asked(Self.off)) connections tried there and no login, \(pings) questions to the one that is there")
        #expect(store.disagreements.isEmpty)
    }
}
