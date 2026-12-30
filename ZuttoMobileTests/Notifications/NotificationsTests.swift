//
//  NotificationsTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
import ZuttoEngine
@testable import ZuttoMobile

/// What the screen about notifications says.
struct NotificationsTests {
    private static let id = Machine.ID(rawValue: "1")

    private static func machine(_ state: NotifyingMachine.State, _ test: NotifyingMachine.Test? = nil) -> NotifyingMachine {
        NotifyingMachine(id: id, name: "Studio", state: state, test: test)
    }

    private static func words(_ machine: NotifyingMachine) -> String {
        String(localized: machine.text)
    }

    private static let states: [NotifyingMachine.State] = [
        .on, .turningOn, .atNextConnection, .tooOld, .serverNotReached, .noCertificates, .lastNotSent, .notOn(said: nil), .sameAs(name: "Attic"),
    ]

    @Test func everyStateSaysSomethingOfItsOwn() {
        #expect(Set(Self.states.map { Self.words(Self.machine($0)) }).count == Self.states.count)
        #expect(Self.words(Self.machine(.on)) == "On")
        #expect(Self.words(Self.machine(.sameAs(name: "Attic"))).contains("Attic"))
    }

    @Test func everyProblemSaysSomethingOfItsOwn() {
        #expect(Set(Notifications.Problem.allCases.map { String(localized: $0.text) }).count == Notifications.Problem.allCases.count)
    }

    /// What became of the message the person asked for counts before where the machine stands.
    @Test func aTestIsSaidWhileThereIsOne() {
        #expect(Self.words(Self.machine(.on, .sending)) == "Sending…")
        #expect(Self.words(Self.machine(.on, .sent)) == "Sent. Waiting for it…")
        #expect(Self.words(Self.machine(.lastNotSent, .arrived)) == "It arrived.")
        #expect(Self.words(Self.machine(.on, .late)) == "Sent, but it did not arrive.")
        #expect(Self.words(Self.machine(.on, .notSent(said: nil))) == "The last message was not sent.")

        // Unless it is known why.
        #expect(Self.words(Self.machine(.serverNotReached, .notSent(said: nil))) == "It cannot reach Zutto’s push server")
    }

    @Test func theMachinesOwnWordsStandUnderIt() {
        #expect(Self.machine(.notOn(said: "no room")).said == "no room")
        #expect(Self.machine(.on, .notSent(said: "not told")).said == "not told")
        #expect(Self.machine(.on).said == nil)
        #expect(Self.machine(.notOn(said: "no room"), .sending).said == nil)
    }

    /// A machine that does not tell has no button, and one that does keeps it while it cannot be
    /// asked, so that nothing moves.
    @Test func onlyAMachineThatTellsHasAButton() {
        #expect(Self.states.filter { Self.machine($0).hasTest } == [.on, .serverNotReached, .noCertificates, .lastNotSent])
    }
}
