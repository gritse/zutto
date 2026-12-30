//
//  AgentProgramTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the agent's program does with a mode, on a system made of values
/// (`AgentSystem`): `daemon` without a socket becomes the system's own daemon, with
/// the system's program and its order, which keeps the catalog and points the
/// system's links at its program; without one of its own it says how it is started.
@Suite(.serialized)
@MainActor
struct AgentProgramTests {
    /// A system whose own daemon keeps a catalog in a folder of the test's, with the
    /// links it is handed, and whose order is the number it is told.
    private static func system(in folder: TemporaryFolder, links: FakeKeeperLinks, daemons: Daemons) -> AgentSystem {
        let program = SessionProgram.agentUnderTest

        return AgentSystem(
            reading: .tool,
            program: { program },
            kinship: Holders.kinshipUnderTest,
            executable: nil,
            build: { nil },
            order: { said, _ in
                said.map { AgentOrder(number: $0, installed: 1) }
            },
            tools: { nil },
            ownDaemon: { program, order, _, log in
                daemons.started.append((program, order))

                let place = CatalogPlace(folder: folder.url.path + "/c")
                let started = await SessionDaemon.startCatalog(
                    place,
                    besideDaemon: folder.url.path + "/d",
                    program: program,
                    build: nil,
                    order: order,
                    links: links,
                    kinship: Holders.kinshipUnderTest,
                    holderShell: "/bin/cat",
                    log: log
                )

                guard case .served(let catalog) = started else {
                    return EX_SOFTWARE
                }

                catalog.close()

                return EXIT_SUCCESS
            },
            ownConnect: nil,
            sending: { NoPushSending() }
        )
    }

    /// The own daemons the system was asked for, with what they were handed.
    @MainActor
    private final class Daemons {
        var started: [(program: SessionProgram, order: AgentOrder?)] = []
    }

    @Test func daemonWithoutASocketIsTheSystemsOwnAndPointsItsLinksAtItsProgram() async throws {
        let folder = try TemporaryFolder.short()
        let links = FakeKeeperLinks()
        let daemons = Daemons()
        let system = Self.system(in: folder, links: links, daemons: daemons)

        let status = await AgentProgram.status(of: .daemon(socket: nil, agent: 5), system: system)

        #expect(status == EXIT_SUCCESS)
        #expect(daemons.started.map(\.program) == [.agentUnderTest])
        #expect(daemons.started.map(\.order) == [AgentOrder(number: 5, installed: 1)])
        #expect(links.pointed == [SessionProgram.agentUnderTest.executable])
        #expect(links.loginJobsRemoved == 0)
    }

    @Test func daemonOfASystemWithoutItsOwnNeedsASocket() async throws {
        let folder = try TemporaryFolder.short()
        let daemons = Daemons()
        let base = Self.system(in: folder, links: FakeKeeperLinks(), daemons: daemons)
        let system = AgentSystem(
            reading: base.reading,
            program: base.program,
            kinship: base.kinship,
            executable: nil,
            build: base.build,
            order: base.order,
            tools: base.tools,
            ownDaemon: nil,
            ownConnect: nil,
            sending: { NoPushSending() }
        )

        let status = await AgentProgram.status(of: .daemon(socket: nil), system: system)

        #expect(status == EX_USAGE)
        #expect(daemons.started.isEmpty)
    }
}
