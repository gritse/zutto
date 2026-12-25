//
//  RemoteEndingTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// How a program's end is answered in the shared library's words, as a table with a
/// row for everything `ZuttoSSH` can say, and what the library then reads from it.
nonisolated struct RemoteEndingTests {
    struct Row: Sendable, CustomTestStringConvertible {
        let end: SSHProgramEnd
        let how: RemoteEnding
        let said: String

        var testDescription: String {
            "\(end)"
        }
    }

    private static let complaint = "zutto-session: not found\n"

    static let rows = [
        Row(end: .exited(0), how: .exited(0), said: complaint),
        Row(end: .exited(69), how: .exited(69), said: complaint),
        Row(end: .exited(127), how: .exited(127), said: complaint),
        Row(end: .signalled("TERM"), how: .cutShort, said: "a signal ended the program on the machine"),
        Row(end: .signalled("text of the machine's choosing"), how: .cutShort, said: "a signal ended the program on the machine"),
        Row(end: .noStatus, how: .cutShort, said: "the program ended without a status"),
        Row(end: .cutOff(.linkEnded(.machineClosed)), how: .cutShort, said: "the connection to the machine ended"),
        Row(end: .cutOff(.linkEnded(.closedHere)), how: .cutShort, said: "the connection to the machine ended"),
        Row(end: .cutOff(.linkEnded(.broke("NIOSSHError"))), how: .cutShort, said: "the connection to the machine ended"),
        Row(end: .cutOff(.writeFailed("ChannelError")), how: .cutShort, said: "what was sent to the program could not be handed to the connection"),
        Row(end: .cutOff(.writeStuck), how: .cutShort, said: "what was sent to the program did not leave in time"),
        Row(end: .closedHere, how: .unknown, said: ""),
        Row(end: .notYet, how: .unknown, said: ""),
    ]

    @Test(arguments: rows)
    func aProgramsEndIsAnsweredInTheWordsOfSSHAsAProgram(row: Row) {
        let ending = RemoteEnding.of(row.end, said: Self.complaint)

        #expect(ending.how == row.how)
        #expect(ending.said == row.said)
    }

    /// Asked of `MachineProgram.ending`: never a 255 of its own, which reads as a machine
    /// not reached. Only a program that itself ended with 255 says it.
    @Test func no255IsMadeHere() {
        for row in Self.rows {
            #expect(RemoteEnding.of(row.end, said: "").how != .exited(RemoteStatus.sshFailed), "\(row.end)")
        }

        #expect(RemoteEnding.of(.exited(255), said: "").how == .exited(255))
    }

    /// A reason made here is read by the library as what it is: none says that the
    /// machine refused one more session, which is `run`'s to throw.
    @Test func noReasonMadeHereReadsAsARefusedSession() {
        for row in Self.rows where row.how == .cutShort {
            #expect(!RemoteStatus.isSessionRefused(row.said), "\(row.end)")
            #expect(RemoteStatus.reason(in: row.said) == row.said, "\(row.end)")
        }
    }

    /// What the channel to a machine's agent makes of each answer: a status is the
    /// agent's program's contract, a cut is a machine not reached, and an end that is
    /// not known says nothing.
    @Test func theAgentsChannelReadsTheAnswers() {
        #expect(RemoteAgentChannel.trouble(of: .unknown, said: "", on: .linux) == nil)
        #expect(RemoteAgentChannel.trouble(of: .exited(0), said: "", on: .linux) == nil)
        #expect(RemoteAgentChannel.trouble(of: .exited(127), said: Self.complaint, on: .linux) == .programNotFound)
        #expect(RemoteAgentChannel.trouble(of: .exited(127), said: Self.complaint, on: .mac) == .notInstalled)

        let cut = RemoteEnding.of(.cutOff(.linkEnded(.machineClosed)), said: "")

        #expect(RemoteAgentChannel.trouble(of: cut.how, said: cut.said, on: .linux) == .notReached("the connection to the machine ended"))
    }

    /// What a tab makes of them once its session spoke: a status of 0 is a session
    /// that ended, and everything else a connection that was lost, never a session
    /// that is gone.
    @Test func aTabReadsTheAnswers() {
        for row in Self.rows {
            let ending = RemoteEnding.of(row.end, said: "")
            let loss = RemoteStatus.loss(ofConnect: ending.how, greeted: true, said: ending.said, on: .linux)

            #expect(loss == (row.end == .exited(0) ? .sessionEnded : .connectionLost), "\(row.end)")
        }
    }
}
