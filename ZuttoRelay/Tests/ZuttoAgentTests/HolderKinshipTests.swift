//
//  HolderKinshipTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay

/// Which holders the system lists are the agent's: for the tool every one, and of no
/// copy, as its system says (`AgentSystem.tool`); for Zutto Agent its own program's,
/// and another copy's beside it (`CopyKinship`, which `AgentSystem.ofThisApp` hands
/// its holders).
@MainActor
struct HolderKinshipTests {
    private static let agent = "/Users/a/Library/Application Support/Zutto/Agents/aaaa/Zutto Agent.app/Contents/MacOS/Zutto Agent"

    private static func holder(_ executable: String) -> HolderProcess {
        HolderProcess(pid: 1, socket: "/t/s", started: 1, executable: executable)
    }

    @Test(arguments: [
        "/usr/local/bin/zutto-session",
        "/home/a/.local/bin/zutto-session",
        "/tmp/older/zutto-session",
        agent,
    ])
    func everyHolderOfTheToolIsItsOwnAndOfNoCopy(executable: String) {
        let kinship = AgentSystem.tool.kinship("/usr/local/bin/zutto-session")

        #expect(kinship.isOwn(Self.holder(executable)))
        #expect(kinship.copy(of: Self.holder(executable)) == nil)
    }

    @Test(arguments: [
        (agent, true, "aaaa" as String?),
        ("/Users/a/Library/Application Support/Zutto/Agents/bbbb/Zutto Agent.app/Contents/MacOS/Zutto Agent", false, "bbbb"),
        ("/Applications/Zutto.app/Contents/Helpers/Zutto Agent.app/Contents/MacOS/Zutto Agent", false, nil),
        ("/usr/local/bin/zutto-session", false, nil),
    ])
    func holdersOfZuttoAgentAreItsOwnProgramsAndItsCopies(executable: String, isOwn: Bool, copy: String?) {
        let kinship = CopyKinship(executable: Self.agent)

        #expect(kinship.isOwn(Self.holder(executable)) == isOwn)
        #expect(kinship.copy(of: Self.holder(executable)) == copy)
    }
}
