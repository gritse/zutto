//
//  LinkTests.swift
//  Zutto
//

import Testing
import ZuttoSSH

/// A connection and its end, against the test's own server: who ended it, what its
/// programs then say, and what the proof says.
@Suite(.timeLimit(.minutes(1)))
struct LinkTests {
    private func connect() async throws -> (TestServer, any SSHLink) {
        let key = SSHSigner.fresh()
        let server = try await TestServer(login: .takes([key.publicKey]))
        let link = try await SSHConnector().link(to: server.server(hostKey: server.hostKey), as: key, limits: .short)

        return (server, link)
    }

    @Test func aConnectionThatAnswersProvesItselfAndOpensNoChannelForIt() async throws {
        let (server, link) = try await connect()

        #expect(await link.proves(within: .seconds(2)))
        #expect(await link.proves(within: .seconds(2)))
        #expect(server.programs == 0)

        link.close()
        await server.stop()
    }

    /// The machine's refusal of the question is its reply. Two at once each have their own, beside
    /// a proof nobody holds the reply of.
    @Test func aMachineAnswersBehindWhatItWasSent() async throws {
        let (server, link) = try await connect()

        async let first = link.answers(silence: .seconds(2), within: .seconds(4))
        async let proof = link.proves(within: .seconds(2))
        async let second = link.answers(silence: .seconds(2), within: .seconds(4))

        #expect(await [first, proof, second] == [true, true, true])
        #expect(server.programs == 0)

        link.close()
        #expect(await link.answers(silence: .seconds(1), within: .seconds(2)) == false)

        await server.stop()
    }

    @Test func closedHereItsProgramsWereClosedHereAndTheMachineSeesItGo() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("echo", within: .seconds(2))

        link.close()

        #expect(await events(of: link) == [.ended(.closedHere)])
        #expect(await program.ended(within: .seconds(2)) == .closedHere)
        #expect(await output(of: program) == "")
        #expect(await eventually { server.connections == 0 })

        // Nothing runs on it any more, and nothing proves it.
        do {
            _ = try await link.run("echo", within: .seconds(2))
            Issue.record("a program ran on a closed connection")
        } catch {
            #expect(error == .ended(.closedHere))
        }

        #expect(await link.proves(within: .seconds(1)) == false)

        await server.stop()
    }

    @Test func endedByTheMachineItsProgramsSayThatTheConnectionWent() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("echo", within: .seconds(2))

        server.cutConnections()

        #expect(await events(of: link) == [.ended(.machineClosed)])
        #expect(await program.ended(within: .seconds(2)) == .cutOff(.linkEnded(.machineClosed)))

        do {
            _ = try await link.run("echo", within: .seconds(2))
            Issue.record("a program ran on a connection that went")
        } catch {
            #expect(error == .ended(.machineClosed))
        }

        await server.stop()
    }

    /// A program closed here says so also when its connection goes before its status
    /// came: a channel that this side closed is no connection that went.
    @Test func aProgramClosedHereBeforeTheConnectionWentWasClosedHere() async throws {
        let (server, link) = try await connect()
        let program = try await link.run("stay", within: .seconds(2))

        program.close()
        server.cutConnections()

        #expect(await program.ended(within: .seconds(2)) == .closedHere)

        await server.stop()
    }

    /// Whatever arrives says that the connection lives, and nothing else does.
    @Test func itSaysWhenTheMachineWasHeardLast() async throws {
        let (server, link) = try await connect()
        let before = link.heard

        try await Task.sleep(for: .milliseconds(50))
        #expect(link.heard == before)

        #expect(await link.proves(within: .seconds(2)))
        #expect(link.heard > before)

        await server.stop()
    }

    @Test func aConnectionNobodyHoldsAnyMoreIsClosed() async throws {
        let key = SSHSigner.fresh()
        let server = try await TestServer(login: .takes([key.publicKey]))

        do {
            let link = try await SSHConnector().link(to: server.server(hostKey: server.hostKey), as: key, limits: .short)

            #expect(await link.proves(within: .seconds(2)))
            #expect(server.connections == 1)
        }

        #expect(await eventually { server.connections == 0 })

        await server.stop()
    }
}
