//
//  ConnectionWordsTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoSSH

/// What whoever asks for a machine's connection is told when there is none, as a
/// table with a row for everything `ZuttoSSH` can say: which troubles wait for the
/// person, and that a reason is a word of the engine's and nothing a trouble carries.
nonisolated struct ConnectionWordsTests {
    struct Row: Sendable, CustomTestStringConvertible {
        let trouble: SSHTrouble
        let told: SessionLaunchError

        var testDescription: String {
            "\(told)"
        }
    }

    private static let shown = SSHHostKey.fresh()

    static let rows = [
        Row(trouble: .offline, told: .hostNotReached(reason: "offline")),
        Row(trouble: .localNetworkDenied, told: .hostNotReached(reason: "localNetworkDenied")),
        Row(trouble: .unknownName, told: .hostNotReached(reason: "unknownName")),
        Row(trouble: .noAnswer, told: .hostNotReached(reason: "noAnswer")),
        Row(trouble: .refused, told: .hostNotReached(reason: "nothingListens")),
        Row(trouble: .tooSlow, told: .hostNotReached(reason: "noAnswer")),
        Row(trouble: .ended(.machineClosed), told: .hostNotReached(reason: "connectionLost")),
        Row(trouble: .ended(.broke("words of the system's")), told: .hostNotReached(reason: "connectionLost")),
        Row(trouble: .channelRefused, told: .hostNotReached(reason: "connectionLost")),
        Row(trouble: .commandRefused, told: .hostNotReached(reason: "commandRefused")),
        Row(trouble: .programNotStarted, told: .hostNotReached(reason: "programNotStarted")),
        Row(trouble: .cancelled, told: .hostNotReached(reason: "givenUp")),
        Row(trouble: .notSSH, told: .needsThePerson(reason: "noSSHInCommon")),
        Row(trouble: .nothingInCommon, told: .needsThePerson(reason: "noSSHInCommon")),
        Row(trouble: .unknownHostKey(shown), told: .needsThePerson(reason: "hostKeyUnknown")),
        Row(trouble: .otherHostKey(shown: shown, kept: .golden), told: .needsThePerson(reason: "hostKeyChanged")),
        Row(trouble: .loginRefused, told: .needsThePerson(reason: "loginRefused")),
        Row(trouble: .keyCannotSign, told: .needsThePerson(reason: "phoneKeyUnusable")),
    ]

    @Test(arguments: rows)
    func aTroubleIsToldAsAMachineNotReachedOrAWayThatWaitsForThePerson(row: Row) {
        #expect(SessionLaunchError(row.trouble) == row.told)

        if case .needsThePerson = row.told {
            #expect(row.trouble.waitsForThePerson)
            #expect(ConnectionPhase.failed(row.trouble).waitsForThePerson)
        } else {
            #expect(!row.trouble.waitsForThePerson)
            #expect(!ConnectionPhase.failed(row.trouble).waitsForThePerson)
        }
    }

    /// What only the person can mend, by what a screen is told.
    @Test func whatWaitsForThePersonIsWhatTheTableSays() {
        let waiting = Set(Self.rows.filter { $0.trouble.waitsForThePerson }.compactMap { Trouble(of: $0.trouble)?.kind })

        #expect(waiting == [.noSSHInCommon, .hostKeyUnknown, .hostKeyChanged, .loginRefused, .phoneKeyUnusable])
        #expect(ConnectionPhase.withoutKey.waitsForThePerson)

        // And of those, what a return to the app asks again: a key that did not sign, a login the machine
        // refused, and another machine at the address, and nothing that leaving the app cannot have mended.
        let again = Self.rows.map(\.trouble).filter(\.isAskedAgainAtAReturn)

        #expect(Set(again.compactMap { Trouble(of: $0)?.kind }) == [.hostKeyChanged, .loginRefused, .phoneKeyUnusable])
        #expect(Self.rows.map(\.trouble).filter(\.isAskedAgainOnAnotherNetwork).compactMap { Trouble(of: $0)?.kind } == [.hostKeyChanged])
        #expect(!ConnectionPhase.heldBack.waitsForThePerson)
        #expect(!ConnectionPhase.unproven.waitsForThePerson && !ConnectionPhase.resting.waitsForThePerson && !ConnectionPhase.idle.waitsForThePerson)
    }

    /// The reasons go to the log in the open and into the catalog's state: each is
    /// one word of the engine's own, whatever the trouble carried.
    @Test func aReasonIsOneWordOfTheEnginesOwn() {
        let words = Set(Trouble.Kind.allCases.map(\.rawValue))
            .union(["givenUp", "away", "connectionOver", "phoneKeyAwaited", "commandRefused", "programNotStarted", "heldBack"])
        let told = Self.rows.map(\.told) + [.away, .connectionOver, .linkGone, .phoneKeyAwaited, .phoneKeyUnusable, .heldBack]

        for failure in told {
            switch failure {
            case .hostNotReached(let reason), .needsThePerson(let reason):
                #expect(words.contains(reason), "\(reason)")

            default:
                Issue.record("\(failure) is neither a machine not reached nor a way that waits for the person")
            }
        }
    }

    /// The shared library takes a way that waits for the person as that, and never
    /// tries it again by itself; everything else is a machine not reached.
    @MainActor @Test(arguments: rows)
    func theSharedLibraryTriesAgainOnlyWhatDoesNotWaitForThePerson(row: Row) {
        let trouble = RemoteAgentChannel.trouble(of: row.told)
        let retry = CatalogRetry(after: trouble, on: .machine("5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E"))

        #expect(retry == (row.trouble.waitsForThePerson ? .never : .growing))
        #expect(trouble.saysTheMachineIsNotReached)
    }
}
