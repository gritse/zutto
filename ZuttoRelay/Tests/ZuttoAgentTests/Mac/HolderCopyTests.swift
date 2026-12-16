//
//  HolderCopyTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport

/// Which programs are copies of the agent beside the daemon's own: those of the
/// copies an update left (`<copies>/<build>/Zutto Agent.app/…`), never the agent
/// inside an app, nor another program of the copy.
struct HolderCopyTests {
    private static let own = "/Users/me/Library/Application Support/Zutto/Agents/aaaa/Zutto Agent.app/Contents/MacOS/Zutto Agent"

    @Test(arguments: [
        ("/Users/me/Library/Application Support/Zutto/Agents/aaaa/Zutto Agent.app/Contents/MacOS/Zutto Agent", true),
        ("/Users/me/Library/Application Support/Zutto/Agents/bbbb/Zutto Agent.app/Contents/MacOS/Zutto Agent", true),
        // The agent inside an app, a copy of the other build kind, and anything
        // else are not.
        ("/Applications/Zutto.app/Contents/Helpers/Zutto Agent.app/Contents/MacOS/Zutto Agent", false),
        ("/Users/me/Library/Application Support/Zutto.debug/Agents/bbbb/Zutto Agent.app/Contents/MacOS/Zutto Agent", false),
        ("/Users/me/Library/Application Support/Zutto/Agents/bbbb/Zutto Agent.app/Contents/MacOS/zutto-session", false),
        ("/Users/me/Library/Application Support/Zutto/Agents/x/y/Zutto Agent.app/Contents/MacOS/Zutto Agent", false),
        ("/Users/me/Library/Application Support/Zutto/Agents/../Zutto Agent.app/Contents/MacOS/Zutto Agent", false),
        ("/usr/local/bin/zutto-session", false),
    ])
    func copyIsAnAgentBesideTheOwnCopy(program: String, isCopy: Bool) {
        #expect(Holders.isCopy(program, besideCopyOf: Self.own) == isCopy)
    }
}
