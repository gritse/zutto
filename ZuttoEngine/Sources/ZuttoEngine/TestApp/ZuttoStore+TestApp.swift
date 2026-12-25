//
//  ZuttoStore+TestApp.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

// For the engine's test app alone, so that the side of a machine's connection that
// the shared library asks, which no screen reaches, can be tried by hand before
// anything rides it.

@_spi(ZuttoEngineDemo)
extension ZuttoStore {
    /// Runs a harmless command on the machine's connection, as whoever follows its
    /// agent will run that agent, and says in a sentence what came of it. It changes
    /// nothing on the machine.
    public func runHarmlessCommand(on id: Machine.ID) async -> String {
        await harmlessCommand(on: id).words
    }
}

extension ZuttoStore {
    /// Asks for the machine's connection as whoever follows its agent will, runs
    /// `cat` there, sends it a line, reads it back, ends its input and asks how it
    /// ended.
    func harmlessCommand(on id: Machine.ID) async -> HarmlessCommand {
        guard let asker = connections.asker(for: id) else {
            return .notOpen("no connection")
        }

        if let failure = await asker.whenOpen() {
            return .notOpen(Self.word(for: failure))
        }

        let program: any MachineProgram

        do throws(SessionLaunchError) {
            program = try await asker.run(line: "cat")
        } catch {
            return .notRun(Self.word(for: error))
        }

        let transport = program.transport
        let line = Array("zutto\n".utf8)

        transport.send(line)

        // A machine that sends nothing back is waited for a few seconds: closing the
        // transport ends what is read.
        let limit = Task { [timing] in
            try? await timing.sleep(for: .seconds(5))
            transport.close()
        }

        var back: [UInt8] = []

        for await bytes in transport.received {
            back += bytes

            if back.count >= line.count {
                break
            }
        }

        limit.cancel()
        transport.close()

        let ending = await program.ending(within: .seconds(2))

        return .ran(echoed: back == line, ending: Self.word(for: ending.how))
    }

    private static func word(for failure: SessionLaunchError) -> String {
        switch failure {
        case .hostNotReached(let reason), .needsThePerson(let reason): reason
        case .sessionsRefused: "sessionsRefused"
        default: "failed"
        }
    }

    private static func word(for ending: RemoteEnding) -> String {
        switch ending {
        case .exited(let status): "status \(status)"
        case .cutShort: "cut short"
        case .unknown: "unknown"
        }
    }
}
